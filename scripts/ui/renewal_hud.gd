extends "res://scripts/hud_v20.gd"
const BACK_KEY = preload("res://scripts/ui/back_key.gd")
const AUTO_SALE_QUESTION = preload("res://scripts/ui/auto_sale_question.gd")
const FixedReview = preload("res://scripts/ui/original_ui/source_main_awakening_review.gd")
const QuantityReview = preload("res://scripts/ui/original_ui/source_main_quantity_review.gd")
const GRADE_COLORS = preload("res://scripts/loot/current523_item_grade.gd")
const ORIGINAL_UI_REQUIRED = preload("res://scripts/ui/original_ui_required_gate.gd")
const FRAME_HITCH = preload("res://scripts/boot/frame_hitch_log.gd")
const BUILD_FLAGS_UI = preload("res://scripts/boot/build_flags.gd")
const WINDOW_TRAIL_SECONDS: int = 10

signal equipment523_open_requested
signal equipment523_preview_requested(action: Dictionary)
signal equipment523_commit_requested(action: Dictionary)
signal equipment523_install_requested(path: String, sha256: String)
var equipment523_view: Control
# Source gives priority1/2 positions but no routing for this local show_message
# API. Source/official lookup did not establish a rule. This numeric connection
# policy is a TWILIGHT estimate under the user's source/search/estimate order.
const LOCAL_SYSTEM_MESSAGE_PRIORITY_ESTIMATE=2

# Debug-build tools. Requests are also checked by the authoritative world.
signal weapon_mastery_requested
signal card_pack_draw_requested(category: String)
signal card_fusion_requested(category: String, grade: String, count: int)
signal blessing_target_requested(scroll_name: String, target_reference: String)
signal secondary_doll_requested(identity: String)
signal secondary_relic_requested(identity: String)
signal option_awakening_open_requested(category: String, target_id: String)
signal option_awakening_feed_requested(category: String, target_id: String, materials: Dictionary)
signal option_awakening_attempt_requested(category: String, target_id: String)
signal playtest_catalog_grant_requested(item_name: String, amount: int)
signal playtest_catalog_variant_grant_requested(source_id: String, amount: int)
signal playtest_aden_grant_requested
signal quickslot_edit_requested(action: String, source_index: int, target: int)
signal original_world_map_image_clicked(payload: Dictionary)
signal consumable_auto_settings_changed(settings: Dictionary)
signal consumable_auto_settings_updated(settings: Dictionary)

signal shop_bulk_buy_requested(item_name: String, quantity: int)
signal warehouse_transfer_requested(item_name: String, quantity: int, direction: String, instance_id: String)
signal npc_teleport_requested(map_id: String)
signal craft_requested(recipe_id: String, batch: int)
signal totem_conversion_requested(recipe_id: int)
signal totem_action_requested(action: String, totem_id: int, material_id: int, revision: int)
signal shop_sell_requested(item_name: String, quantity: int, instance_id: String)
signal npc_dialogue_action_requested(npc_id: String, node_id: String, action: String)
signal quest_complete_requested(quest_id: String)

# UI-only adapter: existing HUD signals remain the sole write interface.
const Layout = preload("res://scripts/ui/reference_layout.gd")
const PointerTransfer = preload("res://scripts/ui/pointer_transfer.gd")
const NavigationMemory = preload("res://scripts/ui/navigation_memory.gd")
var navigation_memory = NavigationMemory.new()
var switching_workspace: bool = false
var combat_log_view: RichTextLabel
const SourceChrome = preload("res://scripts/ui/original_ui/source_common_chrome.gd")
var _source_chrome: Dictionary = {}
var _source_chrome_theme: Theme
var detail_window: PanelContainer
var status_view: Control
var pointer_transfer: Node
var quick_page_buttons: Array[Button] = []
## Old lines leave the field this long after the last one (the client's own
## time is not proven); the history keeps them.
const LOG_REST_SECONDS := 8.0
var _log_rest: Timer
var screen_backdrop: ColorRect

const CardSourcePresentation=preload("res://scripts/cards/source_card_operation_presentation.gd")
const UI = preload("res://scripts/ui/renewal_theme.gd")
const ReferenceSurfaces=preload("res://scripts/ui/reference_surfaces.gd")
const CARD_RULES = preload("res://scripts/card_draw_fusion.gd")
const SourceCardPresentation = preload("res://scripts/ui/source_card_presentation.gd")
const CardOwnership = preload("res://scripts/ui/catalog_card_ownership.gd")
const CARD_REVEAL = preload("res://scripts/ui/card_reveal_stage.gd")
const CardFusionView = preload("res://scripts/ui/card_fusion_view.gd")
var card_reveal_stage: Control
var card_fusion_view: Control
var card_fusion_tab: Button
var card_awakening_tab: Button
var card_fusion_return_category: String = "변신"
const OptionAwakeningView = preload("res://scripts/ui/option_awakening_view.gd")
const OptionAwakeningBorder = preload("res://scripts/ui/option_awakening_border.gd")
const OptionAwakeningReveal = preload("res://scripts/ui/option_awakening_reveal.gd")
const OptionAwakeningTouchButton = preload("res://scripts/ui/native_touch_button.gd")
var option_awakening_state: Dictionary = {}
var option_awakening_snapshot: Dictionary = {}
var option_awakening_view: Control
var option_awakening_button: Button
const HalphasStarEnchant = preload("res://scripts/cards/native_halphas_star_enchant.gd")
var option_awakening_catalog_status: Label
var option_awakening_catalog_border: Control
var option_awakening_reveal: Control
var option_awakening_source_detail: bool = false
var relic_reference_view: Control
var catalog_card_chrome: Node
var companion_detail_view: Node
const RenewalWindowScript = preload("res://scripts/ui/renewal_window.gd")
const Inventory = preload("res://scripts/ui/renewal_inventory.gd")
const CharacterUI = preload("res://scripts/ui/renewal_character.gd")
const Source523SkillImages = preload("res://scripts/ui/source523_skill_buff_images.gd")
var _buff_view_context: Array = []
var _buff_views: Dictionary = {}
var _empty_buff_label: Label
## The original HUD strip while the pack provides it (buff_row is its list
## then), else null and buff_row is the TWILIGHT row.
var _buff_strip: RefCounted
var _own_buff_row: HBoxContainer
## The debuffs on the player (player_debuffs523.gd rows) and their slots in the
## strip's ListView_DBuff. Without the original strip there is no debuff row.
var _debuffs: Array = []
var _debuff_views: Dictionary = {}
const ClassSelectUI = preload("res://scripts/ui/renewal_class_select.gd")
var dungeon_progress_refresh_pending: bool = false
const CraftUI = preload("res://scripts/ui/renewal_crafting.gd")
var growth96_view: Control
var equipment_collection_button: Button
const EnhancementReveal = preload("res://scripts/ui/enhancement_reveal.gd")
var enhancement_reveal: Control
const SAVED_UI_SETTINGS = preload("res://scripts/ui/saved_ui_settings.gd")
var _window_scripts: Dictionary[String, Script] = {}
var quest_view: Control
var quest_refresh_pending: bool = false
var quest_refresh_generation: int = 0
var card_skill_awakening_view: Control
var workspace: PanelContainer
var menu_page: VBoxContainer
var menu_scroll_view: ScrollContainer
## Category row of the full menu (전체 / 캐릭터·성장 / 사냥·모험 / 상점·생활).
## Plain buttons, not an OptionButton: on Android (emulate_mouse_from_touch
## off) its PopupMenu ignored touches, stayed open and swallowed every tap,
## the close X included (user report 2026-11-19).
var menu_category_filter: HBoxContainer
var menu_category_buttons: Array[Button] = []
var menu_category_index: int = 0
var menu_tiles: Array[Control] = []
var menu_original_spaces: Array[Control] = []
var menu_extra_heading: Label
var menu_extra_group_labels: Array[Label] = []
var menu_original_shell: Dictionary={}
var _menu_shell_controller_id: int=0
var active_section: String = ""
var totem_view: Control
var buff_row: HBoxContainer
var exp_readout: Label
var currency_readout: Label
var currency_balances: Dictionary = {}
var coordinates_readout: Label
var quickslot_cooldown_labels: Array[Label] = []
var quickslot_icons: Array[TextureRect] = []
var quickslot_captions: Array[Label] = []
var quickslot_auto_badges: Array[Label] = []
var refresh_clock: float = 0
var log_history: Array[String] = []
var map_records: Array = []
var catalog_grade_filter: String = "전체"
var rarity_filter: OptionButton
var collection_slot_filter: OptionButton
var collection_status: Label
var catalog_drag_icon: TextureRect
var catalog_drag_touch: int = -1
var catalog_drag_mouse: bool = false
var catalog_drag_index: int = -1
var catalog_drag_origin: Vector2 = Vector2.ZERO
var catalog_drag_position: Vector2 = Vector2.ZERO
var catalog_drag_ready: bool = false
var playtest_grant_button: Button
## 2026-11-30: original skill materials are spent by the hundred (정제석 3000,
## 인장석 500): one press hands out 100 of a stackable selected item.
var playtest_grant_bulk_button: Button
const PLAYTEST_BULK_AMOUNT := 100
var playtest_aden_button: Button
var playtest_scroll_buttons: Array[Button] = []
var catalog_body_left: VBoxContainer
var catalog_body_actions: ScrollContainer
var catalog_view_tabs: HBoxContainer
var catalog_list_tab: Button
var catalog_details_tab: Button
var catalog_details_active: bool = false
var catalog_browser_active: bool = false
var catalog_icon_generation: int = 0
var catalog_variant_counts: Dictionary = {}
var skills_view: VBoxContainer
var region_selection: ItemList
var class_picker_initial: bool = false
var class_picker_backdrop: ColorRect
var minimap_mounted: bool = false
var cooldown_shades: Array[ColorRect] = []
const SKILL_COOLDOWN_FILL = preload("res://scripts/ui/original_ui/source_radial_fill.gd")
var catalog_test_tools: VBoxContainer
var companion_window: PanelContainer
var transaction_view: Control
var shop_view: Control
var catalog_view_state: Dictionary = {}
var _catalog_restore_id: String = ""
var catalog_quickslot_button: Button
var pending_quickslot_binding: Dictionary = {}
var quickslot_picker_hint: Label
var catalog_test_toggle: Button
var catalog_clear_button: Button
var catalog_grade_column: VBoxContainer
var catalog_grade_buttons: Dictionary = {}
var card_collection_state: Dictionary = {}
var normal_card_collection_view: Control
var normal_card_collection_category: String="변신"
var normal_card_collection_focus: String=""
var card_controls: VBoxContainer
var card_draw_button: Button
var card_reveal_preview: Button
var card_fusion_grade_select: OptionButton
var card_fusion_button: Button
var card_owned_label: Label
var card_result_label: Label

func _build_v20_status() -> void:
	super._build_v20_status()
	var panel: PanelContainer = v20_layer.get_node("StatusPanel")
	_place(panel,8,8,307,76)
	panel.add_theme_stylebox_override("panel",UI.box(Color(0,0,0,.2),Color(0,0,0,0),0))
	var content: Control = panel.get_child(0)
	content.custom_minimum_size = Vector2(299,68)
	(content.get_child(0) as Control).hide()
	_place(content.get_node("CharacterShortcut"),0,0,44,52)
	_place(v20_level_badge,2,14,43,48)
	v20_level_badge.add_theme_font_size_override("font_size",24)
	_place(v20_status_name,48,0,291,18)
	v20_status_name.add_theme_font_size_override("font_size",11)
	_place(hp_bar,48,20,291,35)
	_place(v20_hp_text,48,18,291,37)
	_place(mp_bar,48,39,291,49)
	_place(v20_mp_text,48,36,291,53)
	_place(v20_stat_text,48,51,291,68)
	v20_stat_text.add_theme_font_size_override("font_size",11)
	for child: Node in v20_layer.get_children():
		if child is Button and is_equal_approx(child.position.x,380.0):
			_place(child,318,8,365,62)
		elif child is Button and is_equal_approx(child.position.x,442.0):
			_place(child,373,8,420,62)
	_place(v20_potion_count,318,43,365,64)
	_place(v20_leaf_count,373,43,420,64)

func set_auto(enabled: bool) -> void:
	super.set_auto(enabled)
	if is_instance_valid(original_main_ui_controller):original_main_ui_controller.refresh_combat()
	if v20_auto_button != null:
		v20_auto_button.text = "AUTO\nON" if enabled else "AUTO"
		v20_auto_button.add_theme_stylebox_override("normal",_round_button_style(.88,42,Color("69c49b") if enabled else UI.BRONZE))

func _build_v20_target() -> void:
	# Keep the map title; do not construct the removed target readout.
	var map_panel_small: PanelContainer = PanelContainer.new()
	map_panel_small.add_theme_stylebox_override("panel", _panel_style(0.68, 4))
	map_panel_small.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_place(map_panel_small, 510.0, 10.0, 770.0, 44.0)
	v20_layer.add_child(map_panel_small)
	v20_map_name = Label.new()
	v20_map_name.text = "아덴 월드"
	v20_map_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v20_map_name.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	v20_map_name.add_theme_font_size_override("font_size", 15)
	v20_map_name.add_theme_color_override("font_color", Color(0.94, 0.87, 0.72, 1.0))
	map_panel_small.add_child(v20_map_name)


func show_target(_monster_name: String, _hp: int, _max_hp: int) -> void:
	pass

func clear_target() -> void:
	if is_instance_valid(target_panel): target_panel.hide()

func set_map_name(value: String) -> void:
	super.set_map_name(value)
	_original_main_map_value=value
	_original_main_has_map_name=true
	if is_instance_valid(original_main_ui_controller):original_main_ui_controller.update_map_name(value)

func _ready() -> void:
	# The base HUD creates most controls. Give them the final theme on entry.
	$Root.theme = UI.make_theme()
	super._ready()
	# Every OptionButton/MenuButton popup list takes Android touches.
	preload("res://scripts/ui/popup_touch_bridge.gd").install(get_window())
	preload("res://scripts/ui/source523_image_assets.gd").bind_native_original_icon_scenes(self)
	call_deferred("_bind_selected_original_main_ui")
	if is_instance_valid(target_panel):
		target_panel.get_parent().remove_child(target_panel)
		target_panel.queue_free()
	target_panel = null
	target_label = null
	target_hp = null
	catalog_drag_icon = TextureRect.new()
	catalog_drag_icon.name = "CatalogDragPreview"
	catalog_drag_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	catalog_drag_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	catalog_drag_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	catalog_drag_icon.custom_minimum_size = Vector2(76, 76)
	catalog_drag_icon.size = Vector2(76, 76)
	catalog_drag_icon.modulate = Color(1,1,1,.86)
	catalog_drag_icon.z_index = 250
	$Root.add_child(catalog_drag_icon)
	catalog_drag_icon.hide()
	screen_backdrop=ColorRect.new()
	screen_backdrop.name="ScreenFocusBackdrop"
	screen_backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	screen_backdrop.z_index=145
	screen_backdrop.hide()
	$Root.add_child(screen_backdrop)
	workspace = RenewalWindowScript.new()
	workspace.quickslot_band_top = quickslot_band_top
	$Root.add_child(workspace)
	workspace.navigate.connect(_navigate)
	workspace.back_requested.connect(_go_back)
	workspace.closed.connect(_close_workspace)
	workspace.visibility_changed.connect(_sync_screen_focus)
	workspace.visibility_changed.connect(func() -> void: _sync_original_bag_cover.call_deferred())
	workspace.resized.connect(_fit_catalog_browser_layout)
	workspace.content.resized.connect(_fit_catalog_browser_layout)
	get_window().size_changed.connect(_fit_catalog_browser_layout)
	# Starting-character selection is a genuine modal on PC and Android.
	class_picker_backdrop = ColorRect.new()
	class_picker_backdrop.name = "ClassSelectionBackdrop"
	class_picker_backdrop.color = Color(0.0,0.0,0.0,0.78)
	class_picker_backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	class_picker_backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	class_picker_backdrop.z_index = 149
	$Root.add_child(class_picker_backdrop)
	class_picker_backdrop.hide()
	joystick.offset_left = 20
	joystick.offset_right = 180
	joystick.offset_top = -244
	joystick.offset_bottom = -84
	get_viewport().size_changed.connect(_fit_hud)
	_polish_hud_chrome()
	_fit_hud()
	SAVED_UI_SETTINGS.apply_saved(self)
	pointer_transfer = PointerTransfer.new()
	$Root.add_child(pointer_transfer)
	pointer_transfer.configure(self)

func _polish_hud_chrome() -> void:
	# The old canvas still owns all HP, MP, combat and touch signals.
	# Restrict the pass to StyleBoxes; never duplicate gameplay state.
	var status: PanelContainer = v20_layer.get_node_or_null("StatusPanel") as PanelContainer
	if status != null:
		status.add_theme_stylebox_override("panel",UI.box(Color(0,0,0,.22),Color(0,0,0,0),0))
	if v20_target_panel != null:
		v20_target_panel.add_theme_stylebox_override("panel",UI.chrome_panel(Color(.045,.024,.025,.88),Color("9d6751"),5))
	if v20_map_name != null:
		v20_map_name.add_theme_color_override("font_color",UI.GOLD)
		_place(v20_map_name.get_parent(),746,16,930,48)
		v20_map_name.add_theme_font_size_override("font_size",13)
		v20_map_name.clip_text = true

# These windows are opened on request. Keep their scripts for subsequent opens
# within this HUD session even after the workspace has freed the window.
func _window_script(path: String) -> Script:
	if not _window_scripts.has(path):
		# Only window scripts (res://scripts/) are loaded here, never a picture.
		if not path.begins_with("res://scripts/"): return null
		_window_scripts[path] = load(path) as Script
	return _window_scripts[path]

func _build_lineage_inventory_ui() -> void:
	lineage_inventory_ui = Inventory.new() as TwilightInventoryUI
	lineage_inventory_ui.new_items_notice_changed.connect(_refresh_inventory_notice)
	lineage_inventory_ui.received_items.connect(_received_items)
	lineage_inventory_ui.name = "LineageInventoryUI"
	lineage_inventory_ui.set("controller",self)
	lineage_inventory_ui.item_activate_requested.connect(activate_original_bag_slot)
	lineage_inventory_ui.quickslot_requested.connect(_register_inventory_quickslot)
	$Root.add_child(lineage_inventory_ui)
	lineage_inventory_ui.set_catalog_data(catalog_data,item_image_index)
	lineage_inventory_ui.set_character_state(character_state)

func _build_lineage_side_ui() -> void:
	lineage_side_ui=CharacterUI.new() as TwilightSideUI
	lineage_side_ui.name="LineageSideUI"
	lineage_side_ui.detailed_stats_requested.connect(open_detailed_status)
	lineage_side_ui.connect("original_page_requested",_on_original_character_page_requested)
	lineage_side_ui.action_requested.connect(_on_lineage_side_action)
	lineage_side_ui.stat_increase_requested.connect(func(value: String) -> void: stat_increase_requested.emit(value))
	lineage_side_ui.connect("class_selection_requested",func() -> void: open_class_selection())
	lineage_side_ui.equipment_requested.connect(func(item: String) -> void:
		if not lineage_inventory_ui.is_visible_in_tree(): show_companion_bag()
		lineage_inventory_ui._select_item(item)
		lineage_inventory_ui.open_selected_info())
	$Root.add_child(lineage_side_ui)
	lineage_side_ui.set_character_state(character_state)

func set_character_state(value: Dictionary) -> void:
	super.set_character_state(value)
	if is_instance_valid(status_view): status_view.refresh(value)
	if is_instance_valid(companion_detail_view):companion_detail_view.refresh()
	if is_instance_valid(relic_reference_view):relic_reference_view.refresh_state()
	if is_instance_valid(original_main_ui_controller):original_main_ui_controller.refresh_menu_state()
	if active_section == "menu" and is_instance_valid(menu_page) and menu_page.is_visible_in_tree(): refresh_collection_menu_notice()
	if is_instance_valid(original_main_ui_controller):original_main_ui_controller.refresh_primary_stats()
	if is_instance_valid(original_main_ui_controller):original_main_ui_controller.refresh_character_stats()

func blocks_keyboard_input() -> bool:
	return blocks_keyboard_input_except_source_editor(null)

## The same for the stick alone: it still walks while another finger holds the
## slot that charges a shot (pointer_transfer.gd).
func blocks_stick_input() -> bool:
	return blocks_keyboard_input_except_source_editor(null, true)

func blocks_keyboard_input_except_source_editor(editor: Control, stick: bool = false) -> bool:
	if get_parent().has_method("_resume_death523") and get_parent().death_recovery.blocked(): return true
	if is_enhancement_presenting() or is_option_awakening_busy(): return true
	if active_section == "option_awakening" and is_instance_valid(option_awakening_view): return true
	var focused: Control = get_viewport().gui_get_focus_owner()
	if (focused is LineEdit or focused is TextEdit) and focused!=editor: return true
	if pointer_transfer != null and pointer_transfer.pointer != -2 and not (stick and pointer_transfer.holds_charge_slot()): return true
	for dialog: Node in $Root.get_children():
		if dialog.name in ["TwilightConfirmation","SpellGroupConversionView"] and dialog.visible: return true
	return false

func blocks_world_input(point: Vector2) -> bool:
	if is_enhancement_presenting() or is_option_awakening_busy() or source_option_awakening_is_open(): return true
	if _source_modal_owns_pointer(): return true
	if original_window_covers_point(point): return true
	# Native ScreenTouch may reach _unhandled_input on passive panel areas.
	# Use the same canvas and clipping coordinates as the real controls so
	# responsive shelves and dragged windows cannot issue a world destination.
	return _control_blocks_world_input($Root,point)

func _control_blocks_world_input(node: Node, point: Vector2) -> bool:
	if node is Control:
		var control: Control = node
		if not control.is_visible_in_tree() or control.is_queued_for_deletion(): return false
		var local: Vector2 = control.get_global_transform_with_canvas().affine_inverse()*point
		var inside: bool = Rect2(Vector2.ZERO,control.size).has_point(local)
		if control.clip_contents and not inside: return false
		if inside and control.mouse_filter != Control.MOUSE_FILTER_IGNORE: return true
	for child: Node in node.get_children():
		# SubViewport content is rendered into a parent Control; its internal
		# coordinates do not belong to the world viewport.
		if child is Viewport: continue
		if _control_blocks_world_input(child,point): return true
	return false

func playtest_tools_enabled() -> bool:
	return preload("res://scripts/boot/build_flags.gd").playtest()

## Verification lines (source ids, grade evidence): debug/dev-UI builds only.
func developer_tools_visible() -> bool:
	return playtest_tools_enabled() and preload("res://scripts/boot/build_flags.gd").developer_ui()

## The item catalog's grant tools (선택 아이템 지급, 주문서 ×10, 변신·인형·성물
## 뽑기권, 아데나 1억): developer builds only. User 2026-12-10 "검수 도구 다
## 빼" replaces the 2026-11-20 decision that kept them on the playtest APK.
func catalog_grant_tools_visible() -> bool:
	return developer_tools_visible()

func _panel_style(alpha: float = .9, radius: int = 3, border: Color = UI.BRONZE) -> StyleBoxFlat:
	var s := UI.box(Color(.035,.045,.055,alpha),border,7)
	s.set_corner_radius_all(radius)
	return s

func _build_v20_buffs() -> void:
	buff_row = HBoxContainer.new()
	buff_row.name = "ActiveEffects"
	buff_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_place(buff_row,12,84,430,128)
	v20_layer.add_child(buff_row)

func _build_v20_top_menu() -> void:
	var panel := PanelContainer.new()
	panel.name = "MainShortcuts"
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_place(panel,950,10,1268,83)
	panel.add_theme_stylebox_override("panel",UI.chrome_panel(Color(.07,.06,.045,.80),UI.BRONZE,4))
	v20_layer.add_child(panel)
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation",4)
	panel.add_child(row)
	for spec: Array in [["shop","상점","shop.png"],["inventory","가방","bag.png"],["skills","스킬","skill.png"],["map","지도","quest.png"],["menu","메뉴","menu.png"]]:
		var id := str(spec[0])
		var b := UI.button("",_navigate.bind(id),Vector2(58,60))
		b.name = "Shortcut_"+id
		b.tooltip_text = str(spec[1])
		b.add_theme_stylebox_override("normal",StyleBoxEmpty.new())
		b.add_theme_stylebox_override("hover",UI.slot_frame(UI.GOLD,true))
		b.add_theme_stylebox_override("pressed",UI.slot_frame(UI.GOLD,true))
		row.add_child(b)
		var artwork := TextureRect.new()
		artwork.texture = UI.icon(id)
		artwork.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		artwork.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		artwork.position = Vector2(11,2)
		artwork.size = Vector2(36,36)
		artwork.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.add_child(artwork)
		var label := UI.label(str(spec[1]),12,UI.TEXT)
		label.position = Vector2(0,40)
		label.size = Vector2(59,16)
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		b.add_child(label)

func _build_v20_right_controls() -> void:
	v20_self_button = UI.button("SELF",_toggle_self_mode,Vector2(68,44))
	v20_self_button.name = "SelfMode"
	v20_self_button.toggle_mode = true
	v20_self_button.tooltip_text = "SELF OFF: 퀵슬롯 버프 자동 재사용 · ON: 수동 사용"
	_place(v20_self_button,1070.5,438,1138.5,494)
	v20_self_button.add_theme_stylebox_override("normal",_round_button_style(.78,28,UI.BRONZE))
	v20_self_button.add_theme_font_size_override("font_size",11)
	v20_layer.add_child(v20_self_button)
	var target := UI.button("",func() -> void: target_pressed.emit())
	target.name = "SelectTarget"
	target.icon = UI.icon("target")
	target.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_place(target,1183.5,437,1241.5,495)
	target.add_theme_stylebox_override("normal",_round_button_style(.78,29,UI.BRONZE))
	target.tooltip_text="대상 선택"
	v20_layer.add_child(target)
	v20_auto_button = UI.button("AUTO",func() -> void: auto_pressed.emit())
	v20_auto_button.name = "AutoHunt"
	_place(v20_auto_button,1062,532,1147,611)
	v20_auto_button.add_theme_stylebox_override("normal",_round_button_style(.92,40,UI.BRONZE))
	v20_auto_button.add_theme_stylebox_override("hover",_round_button_style(.98,40,UI.GOLD))
	v20_auto_button.add_theme_stylebox_override("pressed",_round_button_style(.98,40,UI.GOLD))
	v20_auto_button.add_theme_font_size_override("font_size",15)
	v20_layer.add_child(v20_auto_button)
	auto_button = v20_auto_button
	# Keep the existing wired button and input path used by touch regressions.
	var controls: Control = $Root/RightControls
	controls.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	controls.mouse_filter = Control.MOUSE_FILTER_IGNORE
	controls.z_index = 35
	controls.show()
	$Root/RightControls/AutoButton.hide()
	$Root/RightControls/PotionButton.hide()
	var attack: Button = $Root/RightControls/AttackButton
	attack.custom_minimum_size = Vector2.ZERO
	attack.add_theme_font_size_override("font_size",14)
	attack.text = ""
	attack.icon = UI.icon("attack")
	attack.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	attack.expand_icon = true
	attack.add_theme_constant_override("icon_max_width",86)
	_place(attack,1157,514,1268,625)
	attack.add_theme_stylebox_override("normal",_round_button_style(.9,56,UI.GOLD))
	attack.add_theme_stylebox_override("hover",_round_button_style(.98,56,UI.GOLD))
	attack.add_theme_stylebox_override("pressed",_round_button_style(1.0,56,Color("f2d29a")))

func _build_v20_bottom_bar() -> void:
	var panel := Control.new()
	panel.name = "Quickslots"
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_place(panel,0,0,1280,720)
	v20_layer.add_child(panel)
	v20_skill_container = HBoxContainer.new()
	v20_skill_container.hide()
	panel.add_child(v20_skill_container)
	for index: int in range(10):
		var b := UI.button("",_emit_quickslot.bind(index),Vector2(62,62))
		b.name = "Quickslot_%d" % index
		b.position = Vector2(Layout.quick_x(index),Layout.QUICK_Y)
		b.size = Vector2(62,62)
		b.add_theme_stylebox_override("normal",UI.slot_frame())
		b.add_theme_stylebox_override("hover",UI.slot_frame(UI.GOLD,true))
		b.add_theme_stylebox_override("pressed",UI.slot_frame(UI.GOLD,true))
		panel.add_child(b)
		v20_quickslot_buttons.append(b)
		var icon := TextureRect.new()
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.position = Vector2(4,4)
		icon.size = Vector2(54,54)
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.add_child(icon)
		quickslot_icons.append(icon)
		var caption := UI.label("",12,UI.GOLD)
		caption.position = Vector2(3,40)
		caption.size = Vector2(54,20)
		caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		b.add_child(caption)
		quickslot_captions.append(caption)
		var number := UI.label(str(index+1),9,UI.MUTED)
		number.position = Vector2(4,1)
		b.add_child(number)
		var badge := UI.label("",10,Color("5bd5f5"))
		badge.position = Vector2(14,60)
		b.add_child(badge)
		quickslot_auto_badges.append(badge)
		var shade := ColorRect.new()
		shade.color = Color(0,0,0,.65)
		shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
		shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		shade.hide()
		b.add_child(shade)
		cooldown_shades.append(shade)
		var cooldown := UI.label("",19,Color.WHITE)
		cooldown.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		cooldown.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		cooldown.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		b.add_child(cooldown)
		quickslot_cooldown_labels.append(cooldown)
	for group: int in range(2):
		for page: int in range(5):
			var dot := UI.button(str(page+1),func() -> void:
				if pointer_transfer != null: pointer_transfer.cancel()
				quickslot_edit_requested.emit("page",group,page),Vector2(24,24))
			dot.name = "QuickPage_%d_%d" % [group,page]
			dot.add_theme_font_size_override("font_size",10)
			dot.position = Vector2((550 if group == 0 else 1017)+page*26,690)
			panel.add_child(dot)
			quick_page_buttons.append(dot)
	exp_readout = UI.label("EXP",12,UI.TEXT)
	_place(exp_readout,12,686,314,710)
	v20_layer.add_child(exp_readout)
	exp_bar = ProgressBar.new()
	exp_bar.show_percentage = false
	exp_bar.add_theme_stylebox_override("background",_bar_background())
	exp_bar.add_theme_stylebox_override("fill",_bar_fill(UI.GOLD))
	exp_bar.name = "ExperienceGauge"
	_place(exp_bar,0,717,1280,720)
	v20_layer.add_child(exp_bar)
	var sys := HBoxContainer.new()
	sys.name = "SystemShortcuts"
	_place(sys,238,662,432,698)
	v20_layer.add_child(sys)
	for pair: Array in [["auto","사냥"],["log","기록"],["settings","설정"]]:
		var button := UI.button("",_navigate.bind(str(pair[0])),Vector2(40,36))
		button.icon = UI.icon(str(pair[0]))
		button.tooltip_text = str(pair[1])
		button.add_theme_stylebox_override("normal",StyleBoxEmpty.new())
		sys.add_child(button)
	currency_readout = UI.label("",13,UI.GOLD)
	_place(currency_readout,470,10,733,36)
	v20_layer.add_child(currency_readout)
	coordinates_readout = UI.label("",10,UI.MUTED)
	_place(coordinates_readout,1038,238,1268,258)
	coordinates_readout.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	v20_layer.add_child(coordinates_readout)
	# Tapping the coordinates toggles the 523 map tile inspector (labels of the
	# TI2 blocks near the player, so a screenshot names a broken block).
	# A phone build has no inspector: the tap goes to the field below.
	if BUILD_FLAGS_UI.developer_ui():
		coordinates_readout.mouse_filter = Control.MOUSE_FILTER_STOP
		coordinates_readout.gui_input.connect(_on_coordinates_input)

func _on_coordinates_input(event: InputEvent) -> void:
	if not BUILD_FLAGS_UI.developer_ui() or not event is InputEventScreenTouch or not (event as InputEventScreenTouch).pressed: return
	coordinates_readout.accept_event()
	toggle_tile_inspector()

## Toggles the tile inspector of the current 523 map renderer; returns the new
## state, or null when the current map has none.
func toggle_tile_inspector() -> Variant:
	var world: Node = get_parent()
	var renderer: Variant = world.get("field_renderer") if world != null else null
	if not is_instance_valid(renderer) or not (renderer as Object).has_method("toggle_tile_inspector"):
		show_message("타일 검사는 523 원문 지도에서만 사용할 수 있습니다.")
		return null
	var on: bool = (renderer as Object).call("toggle_tile_inspector")
	show_message("타일 검사 켜짐 · 빨강=미해석 플래그(8/128) · 노랑=반투명 규칙 · 하늘=덮개/오브젝트 · 바닥 일반 타일은 테두리만" if on else "타일 검사 꺼짐")
	return on

func quickslot_index(visible_index: int) -> int:
	return Layout.quick_index(visible_index,get_parent()._quickslot_pages())

func _emit_quickslot(index: int) -> void:
	if pointer_transfer != null and pointer_transfer.suppress_click: return
	quickslot_pressed.emit(quickslot_index(index))

func _build_v20_message_and_log() -> void:
	message_label = UI.label("",16,UI.GOLD)
	message_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	message_label.add_theme_color_override("font_outline_color",Color.BLACK)
	message_label.add_theme_constant_override("outline_size",3)
	_place(message_label,335,170,975,210)
	v20_layer.add_child(message_label)
	log_label = RichTextLabel.new()
	log_label.bbcode_enabled = false
	log_label.scroll_following = true
	log_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	log_label.add_theme_font_size_override("normal_font_size",11)
	log_label.add_theme_color_override("default_color",UI.MUTED)
	# Four lines above the original system message; a longer line is cut at the
	# edge (the chat window has it whole).
	log_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	_place(log_label,197,504,595,556)
	v20_layer.add_child(log_label)
	_log_rest = Timer.new()
	_log_rest.one_shot = true
	_log_rest.wait_time = LOG_REST_SECONDS
	_log_rest.timeout.connect(func() -> void: log_label.clear())
	v20_layer.add_child(_log_rest)

	# Combat history must not cover the playable world with an opaque panel.
	# Full logs remain accessible in the workspace's 전투 기록 tab.
	var clear_panel := StyleBoxEmpty.new()
	log_label.add_theme_stylebox_override("normal",clear_panel)
	log_label.add_theme_stylebox_override("focus",clear_panel)
	log_label.add_theme_color_override("default_color",Color("ebdcbd"))
	log_label.add_theme_font_size_override("normal_font_size",12)
	log_label.add_theme_color_override("font_shadow_color",Color(0,0,0,.95))
	log_label.add_theme_constant_override("shadow_offset_x",1)
	log_label.add_theme_constant_override("shadow_offset_y",1)
	log_label.modulate.a = 1.0

func _fit_hud() -> void:
	if v20_layer == null: return
	var view: Vector2 = get_viewport().get_visible_rect().size
	var factor: float = minf(view.x/1280.0,view.y/720.0)
	var logical: Vector2 = view/maxf(.01,factor)
	v20_layer.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	v20_layer.position = Vector2.ZERO
	v20_layer.size = logical
	v20_layer.scale = Vector2.ONE*factor
	var controls: Control = $Root/RightControls
	controls.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	controls.position = Vector2.ZERO
	controls.size = logical
	controls.scale = Vector2.ONE*factor
	var extra_y: float = logical.y-720
	var extra_x: float = logical.x-1280
	for node: Node in v20_layer.get_children()+controls.get_children():
		if not node is Control: continue
		var control: Control = node
		if not control.has_meta("renewal_base_position"):
			control.set_meta("renewal_base_position",control.position)
		var base: Vector2 = control.get_meta("renewal_base_position")
		control.position = base
		if base.y >= 449 or control.name in ["SelfMode","SelectTarget"]: control.position.y += extra_y
		if base.x >= 943: control.position.x += extra_x
		elif control.name == "Quickslots" or control == v20_target_panel:
			control.position.x += extra_x*.5
	var quick_panel: Control = v20_layer.get_node("Quickslots")
	quick_panel.position = Vector2.ZERO
	quick_panel.size = logical
	for i: int in range(v20_quickslot_buttons.size()):
		v20_quickslot_buttons[i].position = Vector2(Layout.quick_x(i)+(extra_x*.5 if i < 5 else extra_x),Layout.QUICK_Y+extra_y)
	for i: int in range(quick_page_buttons.size()):
		quick_page_buttons[i].position = Vector2((550 if i < 5 else 1017)+(i%5)*26+(extra_x*.5 if i < 5 else extra_x),690+extra_y)
	exp_bar.size.x = logical.x
	joystick.scale = Vector2.ONE*factor
	if workspace != null: workspace.fit_viewport()

func _process(delta: float) -> void:
	var hitch_started: int = FRAME_HITCH.now()
	var hitch_nested: int = FRAME_HITCH.nested()
	_process_step(delta)
	FRAME_HITCH.add_self("hud", hitch_started, hitch_nested)

func _process_step(delta: float) -> void:
	super._process(delta)
	if _notice_left > 0.0 or not _notice_fifo.is_empty(): _tick_system_loot(delta)
	if not _enhancement_told.is_empty(): _tell_enhancement()
	if not minimap_mounted:
		var minimap: Control = $Root.get_node_or_null("FieldMinimap")
		if minimap != null:
			minimap.reparent(v20_layer)
			_place(minimap,1096,88,1264,236)
			minimap_mounted = true
			_fit_hud()
	refresh_clock -= delta
	if refresh_clock>0:
		return
	refresh_clock = .15
	var world: Node = get_parent()
	if world == null or not world.has_method("_update_hud"):
		return
	refresh_card_skill_awakening_growth()
	var actor: Node = world.get("player")
	if actor != null and coordinates_readout != null:
		coordinates_readout.text = "좌표  %d, %d" % [int(actor.global_position.x),int(actor.global_position.y)]
		var current_field = get_parent().field_map
		if current_field is OriginalPlayableField:
			var source_cell: Vector2i = current_field.world_to_cell(actor.global_position) + current_field.coordinates.origin
			# The field cell in the original map grid; "원본" is a developer word.
			coordinates_readout.text = "좌표  %d, %d" % [source_cell.x,source_cell.y]
	var cds: Dictionary = world.get("skill_cooldowns")
	for index: int in range(quickslot_cooldown_labels.size()):
		var remain: float = 0
		var entry: Dictionary = {}
		var absolute: int = quickslot_index(index)
		if absolute<quickslot_entries.size() and quickslot_entries[absolute] is Dictionary:
			entry = quickslot_entries[absolute]
			var cooldowns: Dictionary = world.item_use_cooldowns if entry.get("kind","") == "item" else cds
			remain = float(cooldowns.get(str(entry.get("id","")),0))
		quickslot_cooldown_labels[index].text = "%.1f" % remain if remain>0 else ""
		if index >= cooldown_shades.size():continue
		var shade: ColorRect = cooldown_shades[index]
		shade.visible = remain > 0
		if not shade.is_visible_in_tree():continue
		if entry.get("kind")=="skill":
			var material: ShaderMaterial = shade.get_meta("skill_cooldown_material") if shade.has_meta("skill_cooldown_material") else null
			if material==null:
				material=ShaderMaterial.new()
				material.shader=SKILL_COOLDOWN_FILL.shader()
				shade.set_meta("skill_cooldown_material",material)
			shade.material=material
			SKILL_COOLDOWN_FILL.set_fill_ratio(shade,world.quickslot_skill_cooldown_ratio(entry))
		elif shade.material!=null:
			shade.material=null
	if is_instance_valid(original_main_ui_controller):original_main_ui_controller.refresh_quickslots()
	if workspace != null and workspace.visible:
		workspace.footer.text = "아데나  %s  ·  Lv.%d  ·  %s  ·  Esc로 닫기" % [lineage_inventory_ui._format_number(int(character_state.get("gold",0))),int(character_state.get("level",1)),v20_map_name.text]

func update_player(level: int,hp: int,max_hp: int,mp: int,max_mp: int,experience_value: int,exp_need: int,gold: int) -> void:
	super.update_player(level,hp,max_hp,mp,max_mp,experience_value,exp_need,gold)
	if _player_fields & (PlayerField.HP | PlayerField.MP | PlayerField.LEVEL | PlayerField.GOLD):
		var changed: Dictionary = {}
		if _player_fields & PlayerField.HP:
			changed["hp"] = hp
			changed["max_hp"] = max_hp
		if _player_fields & PlayerField.MP:
			changed["mp"] = mp
			changed["max_mp"] = max_mp
		if _player_fields & PlayerField.LEVEL: changed["level"] = level
		if _player_fields & PlayerField.GOLD: changed["gold"] = gold
		character_state.merge(changed,true)
		if is_instance_valid(lineage_inventory_ui):lineage_inventory_ui.character_state.merge(changed,true)
	if _player_fields & PlayerField.HP:
		# 설정 > 알림 > 체력 알림 설정.
		var hp_warning: String = preload("res://scripts/ui/original_ui/source_option_warnings.gd").hp(hp,max_hp)
		if not hp_warning.is_empty(): show_message(hp_warning)
	if (_player_fields & (PlayerField.HP | PlayerField.MP)) and is_instance_valid(lineage_side_ui):
		lineage_side_ui.update_vitals(hp,max_hp,mp,max_mp)
	if (_player_fields & (PlayerField.LEVEL | PlayerField.EXP)) and exp_readout != null:
		exp_readout.text = "Lv.%d  ·  EXP %.2f%%" % [level,minf(100.0,float(experience_value)*100/maxi(1,exp_need))]
	if _player_fields & PlayerField.GOLD:
		if is_instance_valid(lineage_inventory_ui):
			lineage_inventory_ui.gold_label.text = "아데나  "+lineage_inventory_ui._format_number(gold)
		_refresh_currency_readout(true,false)
		_follow_bag_later()
	if is_instance_valid(original_main_ui_controller):
		original_main_ui_controller.apply_player_values(level,hp,max_hp,mp,max_mp,experience_value,exp_need,gold)

func update_currency_balances(items: Dictionary) -> void:
	var diamonds_changed: bool = false
	var other_coins_changed: bool = false
	for currency_name: String in ["다이아", "명예 코인", "변신 제작 코인", "마법인형 제작 코인", "성물 제작 코인"]:
		var count: int = maxi(0, int(items.get(currency_name, 0)))
		if currency_balances.get(currency_name)==count:continue
		currency_balances[currency_name]=count
		if currency_name=="다이아":diamonds_changed=true
		else:other_coins_changed=true
	if diamonds_changed or other_coins_changed:_refresh_currency_readout(diamonds_changed,other_coins_changed)
	if diamonds_changed and is_instance_valid(original_main_ui_controller):original_main_ui_controller.update_currency_balances(currency_balances)

## The original HUD wallet's Btn_Info: the original 523 재화 정보 window
## (source_main_currency_window) over the existing balances.
func open_currency_info() -> void:
	_open_original_feature("currency_info")

func _refresh_currency_readout(refresh_balance: bool, refresh_tooltip: bool) -> void:
	if currency_readout == null or not is_instance_valid(lineage_inventory_ui):
		return
	if refresh_balance:
		var funds: String = lineage_inventory_ui._format_number(int(character_state.get("gold", 0)))
		var diamonds: String = lineage_inventory_ui._format_number(int(currency_balances.get("다이아", 0)))
		currency_readout.text = "아데나 %s · 다이아 %s" % [funds, diamonds]
	if not refresh_tooltip:return
	currency_readout.tooltip_text = "재화 보유량"
	for currency_name: String in ["명예 코인", "변신 제작 코인", "마법인형 제작 코인", "성물 제작 코인"]:
		currency_readout.tooltip_text += "\n%s  %s" % [currency_name, lineage_inventory_ui._format_number(int(currency_balances.get(currency_name, 0)))]

var _counted_quickslot_name: String = ""
var _quickslot_render_context: Array = []
## Visible slot index -> hash signature of what the slot shows (see _render_quickslots).
var _quickslot_slot_signatures: Dictionary = {}

func set_quickslot_count_state(entries: Array,inventory: Dictionary,buffs: Dictionary,self_enabled: bool,item_name: String) -> void:
	if quickslot_entries==entries: _counted_quickslot_name=item_name
	set_quickslot_state(entries,inventory,buffs,self_enabled)
	_counted_quickslot_name=""

## The owner's bag revision whose counts every slot shows. The bag is also
## published without the slots (opening it), and a light publish draws one name.
var quickslots_revision: int = -1

func set_quickslot_state(entries: Array,inventory: Dictionary,buffs: Dictionary,self_enabled: bool) -> void:
	super.set_quickslot_state(entries,inventory,buffs,self_enabled)
	if _counted_quickslot_name.is_empty():
		var owner_revision: Variant = get_parent().get("ownership_revision") if get_parent() != null else null
		quickslots_revision = owner_revision if owner_revision is int else -1
	if is_instance_valid(original_main_ui_controller):original_main_ui_controller.refresh_combat()
	update_currency_balances(inventory)
	# Main supplies its inventory here even on a fresh game without a save file.
	lineage_inventory_ui.set_inventory(inventory)
	if is_instance_valid(original_main_ui_controller):original_main_ui_controller.refresh_menu_state()
	if active_section == "menu" and is_instance_valid(menu_page) and menu_page.is_visible_in_tree(): refresh_collection_menu_notice()
	_publish_active_buffs(buffs)
	_follow_bag_later()

## The bag already published the exact retained row. Only the matching
## quickslots, weight and any open recipe quote need the new count.
func publish_counted_item_debit(entries: Array, inventory: Dictionary, self_enabled: bool, item_name: String) -> void:
	if quickslot_entries == entries:
		_counted_quickslot_name = item_name
		_render_quickslots(inventory, {})
		_counted_quickslot_name = ""
	else:
		super.set_quickslot_state(entries, inventory, {}, self_enabled)
	if v20_quick_item_buttons.has(item_name):
		v20_quick_item_buttons[item_name].text = str(int(inventory.get(item_name, 0)))
	lineage_inventory_ui._refresh_weight()
	_refresh_open_production()
	_follow_bag_later()

## A window that shows the bag or the sheet follows every publish.
func shows_bag_or_sheet() -> bool:
	if active_section != "" or (workspace != null and workspace.visible): return true
	if not is_instance_valid(original_main_ui_controller): return false
	return ["inventory_is_open", "character_is_open", "stat_detail_window_is_open", "production_window_is_open", "storage_window_is_open", "item_tooltip_is_open"].any(
		func(asked: String) -> bool: return original_main_ui_controller.has_method(asked) and original_main_ui_controller.call(asked))

## The arrows of a shot: the item slots of that stack and, on the original
## slots, the skills that show how many are left.
func publish_counted_ammo(ammo: String, inventory: Dictionary) -> void:
	_counted_quickslot_name = ammo
	_render_quickslots(inventory, {})
	_counted_quickslot_name = ""
	if not is_instance_valid(original_main_ui_controller): return
	var host: Node = get_parent()
	var affected: Array[int] = []
	for index: int in quickslot_captions.size():
		var absolute: int = quickslot_index(index)
		var entry: Variant = quickslot_entries[absolute] if absolute < quickslot_entries.size() else null
		if entry is Dictionary and entry.get("kind") == "skill" and host._quickslot_ammo_source(entry).has("ammo_count"): affected.append(index)
	if not affected.is_empty(): original_main_ui_controller.refresh_quickslots(affected)

func publish_speed_buff_state(buffs: Dictionary, updates: Dictionary) -> void:
	if is_instance_valid(lineage_side_ui):
		lineage_side_ui.character_state.merge(updates, true)
		if is_instance_valid(lineage_side_ui.character_panel) and lineage_side_ui.character_panel.is_visible_in_tree():
			lineage_side_ui.set_character_state(character_state)
	if character_panel != null and character_panel.is_visible_in_tree(): _refresh_character_panel()
	if is_instance_valid(status_view) and status_view.is_visible_in_tree():
		status_view.refresh(character_state, updates.keys())
	if is_instance_valid(original_main_ui_controller): original_main_ui_controller.refresh_character_stats()
	_publish_active_buffs(buffs)

func _publish_active_buffs(buffs: Dictionary) -> void:
	var images: Script = preload("res://scripts/ui/source523_image_assets.gd")
	var source_images_selected: bool = Source523SkillImages.selected()
	var image_pack: RefCounted = images.active() if source_images_selected else null
	var strip: RefCounted = original_main_ui_controller.buff_strip() if is_instance_valid(original_main_ui_controller) and original_main_ui_controller.has_method("buff_strip") else null
	var context: Array = [image_pack.get_instance_id() if image_pack != null else -1, images.original_ui_revision(), source_images_selected, strip.get_instance_id() if strip != null else 0]
	if context != _buff_view_context:
		if is_instance_valid(buff_row): _clear_children(buff_row)
		if _buff_strip != null and is_instance_valid(_buff_strip.debuff_row): _clear_children(_buff_strip.debuff_row)
		if _buff_strip == null: _own_buff_row = buff_row
		_buff_strip = strip
		buff_row = strip.row if strip != null else _own_buff_row
		_buff_views.clear()
		_debuff_views.clear()
		_empty_buff_label = null
		_buff_view_context = context
		if not _debuffs.is_empty(): publish_debuffs(_debuffs)
	var passives: Dictionary = passive_buff_rows()
	var keys: Array = buffs.keys().slice(0, 8)
	if keys.size() < 8: keys.append_array(passives.keys().slice(0, 8 - keys.size()))
	_drop_effect_views(buff_row, _buff_views, keys)
	if keys.is_empty() and _buff_strip == null:
		if not is_instance_valid(_empty_buff_label):
			_empty_buff_label = UI.label("활성 효과 없음", 11, UI.MUTED)
			buff_row.add_child(_empty_buff_label)
	elif is_instance_valid(_empty_buff_label):
		buff_row.remove_child(_empty_buff_label)
		_empty_buff_label.queue_free()
		_empty_buff_label = null
	for index: int in keys.size():
		var key: Variant = keys[index]
		var entry: Variant = buffs.get(key, passives.get(key))
		_show_effect_view(buff_row, _buff_views, index, key, entry if entry is Dictionary else {}, "buff")
	_buff_view_context[1] = images.original_ui_revision()

func _drop_effect_views(list: HBoxContainer, views: Dictionary, kept: Array) -> void:
	for key: Variant in views.keys():
		if kept.has(key): continue
		var button: Button = views[key].button
		list.remove_child(button)
		button.queue_free()
		views.erase(key)

func _show_effect_view(list: HBoxContainer, views: Dictionary, index: int, key: Variant, effect: Dictionary, tab: String) -> void:
	var identity: Dictionary = effect.duplicate()
	identity.erase("remaining")
	var row: Dictionary = views.get(key, {})
	if row.is_empty() or row.identity != identity:
		if not row.is_empty():
			list.remove_child(row.button)
			row.button.queue_free()
		row = _add_active_buff_view(list, str(key), identity, tab)
		views[key] = row
	if row.button.get_index() != index: list.move_child(row.button, index)
	_show_effect_time(row, key, effect)

func _show_effect_time(row: Dictionary, key: Variant, effect: Dictionary) -> void:
	var passive: bool = effect.get("passive", false)
	var time: int = -1 if passive else int(ceil(float(effect.get("remaining", 0))))
	if row.has("time") and row.time == time: return
	row.time = time
	if _buff_strip != null: row.remaining.set_source_text(_buff_strip.time_text(time))
	else: row.remaining.text = "" if passive else "%ds" % time
	var label: String = str(effect.get("display_name", key))
	row.button.tooltip_text = label + (" · 패시브" if passive else " · %d초" % time) + row.missing_hint

## The debuffs on the player: one slot each in the original ListView_DBuff,
## beside the eight slots of the good effects. World calls it when one lands or
## ends, publish_debuff_seconds() once a second while one runs.
func publish_debuffs(rows: Array) -> void:
	_debuffs = rows
	if _buff_strip == null or not is_instance_valid(_buff_strip.debuff_row): return
	var shown: Array = rows.slice(0, _buff_strip.debuff_slots)
	_drop_effect_views(_buff_strip.debuff_row, _debuff_views, shown.map(func(row: Dictionary) -> String: return row.key))
	for index: int in shown.size(): _show_effect_view(_buff_strip.debuff_row, _debuff_views, index, shown[index].key, shown[index].effect, "debuff")

func publish_debuff_seconds(rows: Array) -> void:
	for row: Dictionary in rows:
		if is_instance_valid(_debuff_views.get(row.key, {}).get("button")): _show_effect_time(_debuff_views[row.key], row.key, row.effect)

func passive_buff_detail_values(id: String) -> Dictionary:
	var service: Variant = get_parent().get("original_skills")
	return service.catalog.passive_detail_values(id) if service is Object and service.get("catalog") is Object else {}

func passive_buff_rows() -> Dictionary:
	var service: Variant = get_parent().get("original_skills") if get_parent() != null else null
	var rows: Dictionary = service.catalog.passive_buff_rows() if service is Object and service.get("catalog") is Object else {}
	# The held alignment stage comes first, so eight learned passives never hide it.
	var alignment: Variant = get_parent().get("alignment_buff") if get_parent() != null else null
	var stage: Dictionary = alignment.display_row() if alignment is Object else {}
	# Then the player's rank buffs of the 랭킹 (ai_users/exp_ranking.gd).
	var users: Variant = get_parent().get("ai_users") if get_parent() != null else null
	var ranked: Dictionary = users.state.exp_ranking.player_rows() if users is Object and users.get("state") is Object else {}
	if stage.is_empty() and ranked.is_empty(): return rows
	# The stage is in the key, so an open 버프 정보 window rebuilds on a change.
	var shown: Dictionary = {"alignment_%d" % alignment.stage():stage} if not stage.is_empty() else {}
	shown.merge(ranked)
	shown.merge(rows)
	return shown

func _add_active_buff_view(list: HBoxContainer, key: String, identity: Dictionary, tab: String) -> Dictionary:
	var button := UI.button("", open_buff_info.bind(key, tab), Vector2(36, 42))
	var icon := TextureRect.new()
	var source_image: Dictionary = _source523_buff_image(identity)
	if source_image.handled:
		source_image = Source523SkillImages.apply(icon, source_image, "active_buff_row")
		button.set_meta("source523_buff_image", Source523SkillImages.evidence(source_image))
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.position = Vector2(5, 2)
	icon.size = Vector2(26, 25)
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	button.add_child(icon)
	var remaining: CanvasItem
	if _buff_strip != null:
		remaining = _buff_strip.dress(button, icon)
	else:
		remaining = UI.label("", 10, UI.GOLD)
		remaining.position = Vector2(0, 27)
		remaining.size = Vector2(36, 15)
		remaining.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		button.add_child(remaining)
	button.add_theme_font_size_override("font_size", 10)
	var missing_hint: String = ""
	if source_image.handled and icon.texture == null and not source_image.get("scene_result", {}).get("ok", false):
		missing_hint = " · 원본 아이콘 " + Source523SkillImages.missing_label(source_image)
	list.add_child(button)
	return {"button":button, "remaining":remaining, "identity":identity.duplicate(true), "missing_hint":missing_hint}

## A tap on the active effect row: the original 523 버프 정보 window
## (source_main_buff_info_window); the character window without it.
func open_buff_info(key: String = "", tab: String = "buff") -> void:
	if _open_original_feature("buff_info", [key, tab]):return
	open_character()

func _source523_buff_image(effect: Dictionary) -> Dictionary:
	var service: RefCounted = get_parent().get("original_skills")
	var source: RefCounted
	var record: Dictionary = {}
	if service != null and service.get("catalog") != null:
		var catalog: RefCounted = service.get("catalog")
		source = catalog.get("source523")
		if get_parent().has_method("_skill_record"):
			record = get_parent()._skill_record(str(effect.get("skill_id","")))
	return Source523SkillImages.describe_buff(effect,"OnIconID",source,record)

func _render_quickslots(inventory: Dictionary,_buffs: Dictionary) -> void:
	var host: Node = get_parent()
	var pages: Array = host._quickslot_pages()
	var context: Array = [pages[0],pages[1],host.get("job_class"),
		lineage_inventory_ui.native_inventory_asset_revision if is_instance_valid(lineage_inventory_ui) else -1,
		preload("res://scripts/ui/source523_image_assets.gd").original_ui_revision()]
	if not _counted_quickslot_name.is_empty() and context==_quickslot_render_context:
		var affected: Array[int] = []
		for index: int in quickslot_captions.size():
			var absolute: int = quickslot_index(index)
			if absolute>=quickslot_entries.size() or not quickslot_entries[absolute] is Dictionary: continue
			var entry: Dictionary = quickslot_entries[absolute]
			if entry.get("kind")!="item" or entry.get("id")!=_counted_quickslot_name: continue
			var count: int = host._quickslot_item_count(entry) if entry.has("instance_id") or entry.has("catalog_source") else int(inventory.get(_counted_quickslot_name,0))
			# The next ordinary publish compares with what is shown now.
			var drawn: Variant = _quickslot_slot_signatures.get(index)
			if drawn is Array and drawn.size() == 4: drawn[3] = count
			if quickslot_captions[index].text == str(count): continue
			quickslot_captions[index].text=str(count)
			quickslot_icons[index].modulate=Color.WHITE if count>0 else Color(.4,.4,.4)
			affected.append(index)
		if not affected.is_empty() and is_instance_valid(original_main_ui_controller):
			original_main_ui_controller.refresh_quickslots(affected)
		return
	# Each slot keeps the hash signature of what it shows (entry, item record
	# and count, or skill record). A publish redraws only slots whose
	# signature changed; a count-only change updates the caption. Pages, job,
	# catalog images and original UI revision are in `context`: any change
	# there redraws every slot as before. Guardian skill pictures also follow
	# growth state, so those slots are always redrawn.
	var same_context: bool = context == _quickslot_render_context
	if not same_context: _quickslot_slot_signatures.clear()
	_quickslot_render_context = context
	var full_refresh: bool = not same_context
	var counted: Array[int] = []
	for index: int in range(quickslot_icons.size()):
		var button: Button = v20_quickslot_buttons[index]
		var absolute: int = quickslot_index(index)
		var valid_entry: bool=absolute<quickslot_entries.size() and quickslot_entries[absolute] is Dictionary and not quickslot_entries[absolute].is_empty()
		var visual_kind: String=("item" if quickslot_entries[absolute].get("kind","")=="item" else "skill") if valid_entry else "empty"
		var slot_count: int = 0
		var slot_record: Dictionary = {}
		var slot_skill: Dictionary = {}
		var signature: Variant = ["empty"]
		if visual_kind == "item":
			var item_entry: Dictionary = quickslot_entries[absolute]
			var item_id: String = str(item_entry.get("id",""))
			slot_count = host._quickslot_item_count(item_entry) if item_entry.has("instance_id") or item_entry.has("catalog_source") else int(inventory.get(item_id,0))
			slot_record = host._quickslot_display_item(item_entry) if item_entry.has("catalog_source") \
				else lineage_inventory_ui._find_item_record(host._quickslot_item_reference(item_entry))
			signature = ["item", hash(item_entry), hash(slot_record), slot_count]
		elif visual_kind == "skill":
			var skill_entry: Dictionary = quickslot_entries[absolute]
			slot_skill = get_parent()._skill_record(str(skill_entry.get("skill_id",skill_entry.get("id",""))))
			signature = null if slot_skill.get("origin") == "TWILIGHT_GUARDIAN523" else ["skill", hash(skill_entry), hash(slot_skill)]
		var previous: Variant = _quickslot_slot_signatures.get(index)
		if same_context and signature != null and previous == signature: continue
		if same_context and signature is Array and previous is Array and signature[0] == "item" and previous[0] == "item" \
				and signature[1] == previous[1] and signature[2] == previous[2]:
			quickslot_captions[index].text = str(slot_count)
			quickslot_icons[index].modulate = Color.WHITE if slot_count > 0 else Color(.4,.4,.4)
			_quickslot_slot_signatures[index] = signature
			counted.append(index)
			continue
		full_refresh = true
		if signature == null: _quickslot_slot_signatures.erase(index)
		else: _quickslot_slot_signatures[index] = signature
		if visual_kind=="empty" or quickslot_icons[index].get_meta("source523_quickslot_kind","")!=visual_kind:
			UI.clear_item_visual(quickslot_icons[index])
			Source523SkillImages.clear(quickslot_icons[index])
		quickslot_icons[index].set_meta("source523_quickslot_kind",visual_kind)
		quickslot_icons[index].texture = null
		quickslot_captions[index].text = ""
		quickslot_auto_badges[index].text = ""
		button.text = ""
		button.icon = null
		button.tooltip_text = "빈 퀵슬롯 · 아이템/스킬을 끌어 등록"
		button.add_theme_stylebox_override("normal",UI.slot_frame())
		if absolute >= quickslot_entries.size() or not quickslot_entries[absolute] is Dictionary: continue
		var entry: Dictionary = quickslot_entries[absolute]
		if entry.is_empty(): continue
		var id: String = str(entry.get("id",""))
		button.tooltip_text = (id if BUILD_FLAGS_UI.developer_ui() else id.get_slice(" · 원본#",0))+" · 아래로 끌기: AUTO / 위로 끌기: 해제"
		if entry.get("kind","") == "item":
			UI.apply_item_visual(quickslot_icons[index],slot_record,id,item_image_index.get("아이템",{}),"quickslot")
			quickslot_captions[index].text = str(slot_count)
			quickslot_icons[index].modulate = Color.WHITE if slot_count > 0 else Color(.4,.4,.4)
		else:
			var skill: Dictionary = slot_skill
			var source_image: Dictionary = Source523SkillImages.describe_guardian_skill(skill,get_parent().get("growth")) if skill.get("origin") == "TWILIGHT_GUARDIAN523" else Source523SkillImages.describe_skill(skill)
			if source_image.handled:
				source_image=Source523SkillImages.apply(quickslot_icons[index],source_image,"skill_quickslot")
				if quickslot_icons[index].texture == null and not source_image.get("scene_result",{}).get("ok",false):
					quickslot_captions[index].text = Source523SkillImages.missing_label(source_image)
			else:
				Source523SkillImages.clear(quickslot_icons[index])
				# Only the original 523 skill picture; old icon files are never read.
				quickslot_icons[index].texture = null
			quickslot_icons[index].modulate = Color.WHITE
			if bool(entry.get("form_on",false)): quickslot_captions[index].text = "ON"
		if bool(entry.get("auto",false)):
			quickslot_auto_badges[index].text = "AUTO"
			button.add_theme_stylebox_override("normal",UI.slot_frame(Color("4db3d5"),true))
	if not same_context:
		if is_instance_valid(quickslot_picker_hint): quickslot_picker_hint.text = "왼쪽 %d페이지 · 오른쪽 %d페이지" % [int(pages[0])+1,int(pages[1])+1]
		for i: int in range(quick_page_buttons.size()):
			quick_page_buttons[i].add_theme_stylebox_override("normal",UI.tab_frame(i%5 == int(pages[i/5])))
	if is_instance_valid(original_main_ui_controller):
		if full_refresh: original_main_ui_controller.refresh_quickslots()
		elif not counted.is_empty(): original_main_ui_controller.refresh_quickslots(counted)

func append_log(value: String) -> void:
	if _craft_report_held(value,false):return
	value = preload("res://scripts/ui/release_text.gd").notice(value)
	value = preload("res://scripts/ui/source523_item_identity.gd").screen_text(value)
	log_history.append(value)
	if log_history.size()>120:
		log_history.pop_front()
	super.append_log(value)
	if _log_rest != null and _log_rest.is_inside_tree(): _log_rest.start()
	if active_section != "log": return
	if is_instance_valid(original_main_ui_controller) and original_main_ui_controller.feature_window_is_open("combat_log"):
		if not original_main_ui_controller.feature_window("combat_log").system_only: original_main_ui_controller.feature_window("combat_log").update_lines()
	elif is_instance_valid(combat_log_view) and not combat_log_view.is_queued_for_deletion():
		combat_log_view.text = "\n".join(log_history)

func show_message(text: String) -> void:
	# The original 카드 뽑기 window covers the screen: the grant line stays in
	# the log (callers append it) and does not lie over the cards.
	if original_gacha_reveal_open():return
	if _craft_report_held(text,true):return
	_show_local_message(text)

## A refusal of the player's own use while the result is open (hud.gd): the
## grant-line hold above does not apply to it.
func show_reveal_refusal(text: String) -> void:
	append_log(text)
	_show_local_message(text)

func _show_local_message(text: String) -> void:
	super.show_message(text)
	_original_system_message_priority=LOCAL_SYSTEM_MESSAGE_PRIORITY_ESTIMATE
	_original_system_message_routing={"kind":"TWILIGHT_ESTIMATE","field":"local_show_message_priority","value":2,"original_rule_confirmed":false}
	if is_instance_valid(original_main_ui_controller):
		original_main_ui_status["system_message"]=original_main_ui_controller.set_system_message_priority(_original_system_message_priority,_original_system_message_routing)

func show_source_system_message(text: String, explicit_priority: int) -> Dictionary:
	if explicit_priority not in [1,2]:return {"ok":false,"code":"source_system_message_explicit_priority_1_or_2_required"}
	super.show_message(text)
	_original_system_message_priority=explicit_priority
	_original_system_message_routing={"kind":"explicit_caller_priority","value":explicit_priority,"original_rule_confirmed":false}
	if not is_instance_valid(original_main_ui_controller):return {"ok":false,"code":"source_system_message_original_controller_unavailable","existing_message_retained":true}
	var result: Dictionary=original_main_ui_controller.set_system_message_priority(_original_system_message_priority,_original_system_message_routing)
	original_main_ui_status["system_message"]=result
	return result

func _notification(what: int) -> void:
	BACK_KEY.notified(self,what)

func _unhandled_key_input(event: InputEvent) -> void:
	if get_parent().has_method("_resume_death523") and get_parent().death_recovery.blocked(): return
	if is_instance_valid(original_main_ui_controller) and original_main_ui_controller.feature_window_is_open("combat_log") and event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE:
		# Like its X: only this window closes, an open bag stays under it.
		_close_workspace()
		get_viewport().set_input_as_handled()
		return
	if source_awakening_result_is_open() and event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE:
		original_main_ui_controller.feature_window("awakening_result").advance_or_dismiss()
		get_viewport().set_input_as_handled()
		return
	if is_enhancement_presenting() or is_option_awakening_busy():
		return
	if BACK_KEY.is_press(event):
		if BACK_KEY.step(self):
			get_viewport().set_input_as_handled()
			return
		if is_instance_valid(original_main_ui_controller) and original_main_ui_controller.back_from_hadin_map():
			get_viewport().set_input_as_handled()
			return
		if is_instance_valid(original_main_ui_controller) and original_main_ui_controller.has_method("cancel_refine_preview") and original_main_ui_controller.cancel_refine_preview():
			get_viewport().set_input_as_handled()
			return
		if is_instance_valid(original_main_ui_controller) and original_main_ui_controller.has_method("close_probability_popup") and original_main_ui_controller.close_probability_popup():
			get_viewport().set_input_as_handled()
			return
		if is_instance_valid(original_main_ui_controller) and original_main_ui_controller.crafting_search_is_open():
			original_main_ui_controller.close_crafting_search()
			get_viewport().set_input_as_handled()
			return
		if is_instance_valid(original_main_ui_controller):
			var skill_window: RefCounted=original_main_ui_controller.skill_window()
			if skill_window!=null and skill_window.detail_is_open():
				skill_window.close_detail()
				get_viewport().set_input_as_handled()
				return
		if is_instance_valid(original_main_ui_controller) and original_main_ui_controller.inventory_search_is_open():
			original_main_ui_controller.close_inventory_search()
			get_viewport().set_input_as_handled()
			return
		if is_instance_valid(original_main_ui_controller) and ((original_main_ui_controller.has_method("domination_window_is_open") and original_main_ui_controller.domination_window_is_open()) or (original_main_ui_controller.has_method("status_board_is_open") and original_main_ui_controller.status_board_is_open()) or (original_main_ui_controller.has_method("emblem_window_is_open") and original_main_ui_controller.emblem_window_is_open()) or (original_main_ui_controller.has_method("refine_window_is_open") and original_main_ui_controller.refine_window_is_open()) or (original_main_ui_controller.has_method("enchant_window_is_open") and original_main_ui_controller.enchant_window_is_open()) or (original_main_ui_controller.has_method("production_window_is_open") and original_main_ui_controller.production_window_is_open()) or (original_main_ui_controller.has_method("teleport_window_is_open") and original_main_ui_controller.teleport_window_is_open()) or (original_main_ui_controller.has_method("clan_window_is_open") and original_main_ui_controller.clan_window_is_open()) or (original_main_ui_controller.has_method("storage_window_is_open") and original_main_ui_controller.storage_window_is_open()) or (original_main_ui_controller.has_method("store_window_is_open") and original_main_ui_controller.store_window_is_open()) or (original_main_ui_controller.has_method("dungeon_window_is_open") and original_main_ui_controller.dungeon_window_is_open()) or (original_main_ui_controller.has_method("death_window_is_open") and original_main_ui_controller.death_window_is_open()) or (original_main_ui_controller.has_method("skill_window_is_open") and original_main_ui_controller.skill_window_is_open())):
			_close_workspace()
			get_viewport().set_input_as_handled()
			return
		if original_inventory_is_open():
			if original_inventory_move_pending() or original_main_ui_controller.inventory_multi_pending():
				original_main_ui_controller.cancel_inventory_move()
				get_viewport().set_input_as_handled()
				return
			# One press closes one window: the bag stays open under others.
			if workspace != null and workspace.visible:
				_go_back()
				get_viewport().set_input_as_handled()
				return
			if not original_main_ui_controller.inventory_is_topmost():
				if original_main_ui_controller.world_map_is_open(): original_main_ui_controller.close_world_map()
				else: _close_workspace()
				get_viewport().set_input_as_handled()
				return
			original_main_ui_controller.close_inventory()
			_close_workspace()
			get_viewport().set_input_as_handled()
			return
		if is_instance_valid(original_main_ui_controller) and original_main_ui_controller.has_method("shop_window_is_open") and original_main_ui_controller.shop_window_is_open():
			original_main_ui_controller.close_shop_window()
			_close_workspace()
			get_viewport().set_input_as_handled()
			return
		if is_instance_valid(original_main_ui_controller) and original_main_ui_controller.has_method("change_window_is_open") and original_main_ui_controller.change_window_is_open():
			original_main_ui_controller.close_change_window()
			_close_workspace()
			get_viewport().set_input_as_handled()
			return
		if is_instance_valid(original_main_ui_controller) and original_main_ui_controller.has_method("quest_window_is_open") and original_main_ui_controller.quest_window_is_open():
			original_main_ui_controller.close_quest_window()
			_close_workspace()
			get_viewport().set_input_as_handled()
			return
		if is_instance_valid(original_main_ui_controller) and original_main_ui_controller.world_map_is_open():
			original_main_ui_controller.close_world_map()
			get_viewport().set_input_as_handled()
			return
		if is_instance_valid(original_main_ui_controller) and original_main_ui_controller.has_method("stat_detail_window_is_open") and original_main_ui_controller.stat_detail_window_is_open():
			original_main_ui_controller.close_stat_detail_window()
			get_viewport().set_input_as_handled()
			return
		if is_instance_valid(detail_window) and detail_window.visible:
			detail_window.hide()
			get_viewport().set_input_as_handled()
			return
		if is_instance_valid(original_main_ui_controller) and original_main_ui_controller.character_is_open():
			_close_workspace()
			get_viewport().set_input_as_handled()
			return
		if is_instance_valid(original_main_ui_controller) and original_main_ui_controller.npc_dialogue_is_open():
			_close_workspace()
			get_viewport().set_input_as_handled()
			return
		if lineage_inventory_ui.detail_active and lineage_inventory_ui.is_visible_in_tree():
			lineage_inventory_ui.detail_active = false
			lineage_inventory_ui._reflow()
			get_viewport().set_input_as_handled()
			return
		if active_section == "skills" and is_instance_valid(skills_view):
			var browser: Control = skills_view.cards.get_parent().get_parent()
			if browser.detail_active:
				browser.detail_active = false
				browser.reflow()
				get_viewport().set_input_as_handled()
				return
		get_viewport().set_input_as_handled()
		if workspace != null and workspace.visible: _go_back()
		else: BACK_KEY.quit_prompt(self)

func _close_workspace() -> void:
	quest_refresh_generation += 1
	quest_refresh_pending = false
	# The original bag closes only by its own X (and the back key with nothing
	# else open): closing another window leaves it open (user report: the bag
	# must not close when another window opens or closes).
	if is_instance_valid(original_main_ui_controller):original_main_ui_controller.close_character()
	if is_instance_valid(original_main_ui_controller):original_main_ui_controller.close_npc_dialogue()
	if is_instance_valid(original_main_ui_controller):original_main_ui_controller.close_enhance_action()
	# A reward's item information popup (source_reward_item_info) closes with its window.
	if is_instance_valid(original_main_ui_controller) and original_main_ui_controller.has_method("close_item_tooltip"):original_main_ui_controller.close_item_tooltip()
	if is_instance_valid(original_main_ui_controller):original_main_ui_controller.close_quest_controls()
	if is_instance_valid(original_main_ui_controller) and original_main_ui_controller.has_method("close_quest_window"):original_main_ui_controller.close_quest_window()
	if is_instance_valid(original_main_ui_controller) and original_main_ui_controller.has_method("close_shop_window"):original_main_ui_controller.close_shop_window()
	if is_instance_valid(original_main_ui_controller) and original_main_ui_controller.has_method("close_change_window"):original_main_ui_controller.close_change_window()
	if is_instance_valid(companion_detail_view):companion_detail_view.deactivate()
	if is_instance_valid(catalog_card_chrome):catalog_card_chrome.deactivate()
	if is_instance_valid(relic_reference_view):relic_reference_view.deactivate()
	if is_instance_valid(original_main_ui_controller) and original_main_ui_controller.has_method("close_domination_window"):original_main_ui_controller.close_domination_window()
	if is_instance_valid(original_main_ui_controller) and original_main_ui_controller.has_method("close_status_board"):original_main_ui_controller.close_status_board()
	if is_instance_valid(original_main_ui_controller) and original_main_ui_controller.has_method("close_death_window"):original_main_ui_controller.close_death_window()
	if is_instance_valid(original_main_ui_controller) and original_main_ui_controller.has_method("close_skill_window"):original_main_ui_controller.close_skill_window()
	if is_instance_valid(original_main_ui_controller) and original_main_ui_controller.has_method("close_emblem_window"):original_main_ui_controller.close_emblem_window()
	if is_instance_valid(original_main_ui_controller) and original_main_ui_controller.has_method("close_refine_window"):original_main_ui_controller.close_refine_window()
	if is_instance_valid(original_main_ui_controller) and original_main_ui_controller.has_method("close_clan_window"):original_main_ui_controller.close_clan_window()
	if is_instance_valid(original_main_ui_controller) and original_main_ui_controller.has_method("close_storage_window"):original_main_ui_controller.close_storage_window()
	if is_instance_valid(original_main_ui_controller) and original_main_ui_controller.has_method("close_store_window"):original_main_ui_controller.close_store_window()
	if is_instance_valid(original_main_ui_controller) and original_main_ui_controller.has_method("close_dungeon_window"):original_main_ui_controller.close_dungeon_window()
	if is_instance_valid(original_main_ui_controller) and original_main_ui_controller.has_method("close_teleport_window"):original_main_ui_controller.close_teleport_window()
	if is_instance_valid(original_main_ui_controller) and original_main_ui_controller.has_method("close_production_window"):original_main_ui_controller.close_production_window()
	if is_instance_valid(original_main_ui_controller) and original_main_ui_controller.has_method("close_enchant_window"):original_main_ui_controller.close_enchant_window()
	if is_instance_valid(original_main_ui_controller) and original_main_ui_controller.has_method("close_dissolve_confirm"):original_main_ui_controller.close_dissolve_confirm()
	if is_instance_valid(original_main_ui_controller) and original_main_ui_controller.has_method("close_drop_confirm"):original_main_ui_controller.close_drop_confirm()
	if is_instance_valid(original_main_ui_controller) and original_main_ui_controller.has_method("close_acquisition"):original_main_ui_controller.close_acquisition()
	if is_instance_valid(original_main_ui_controller) and original_main_ui_controller.has_method("close_feature_windows"):original_main_ui_controller.close_feature_windows()
	_retire_original_menu_status()
	if active_section == "emblems": get_parent().growth.rerolls.clear()
	if class_picker_initial:
		return
	catalog_icon_generation += 1
	if workspace != null and workspace.visible:
		if not switching_workspace: _presentation_transition()
		navigation_memory.capture(active_section,workspace.content)
	if not switching_workspace:
		navigation_memory.clear_history()
	combat_log_view = null
	pending_quickslot_binding.clear()
	if catalog_browser_active and active_section in ["아이템","변신","마법인형","성물"] and catalog_list != null:
		catalog_view_state[active_section] = {"query":catalog_search.text,"grade":catalog_grade_filter,"page":catalog_page,"id":str(selected_catalog_record.get("sourceId",selected_catalog_record.get("name",""))),"scroll":catalog_list.get_v_scroll_bar().value}
	if pointer_transfer != null: pointer_transfer.cancel()
	for dialog: Node in $Root.get_children():
		if dialog.name == "TwilightConfirmation" and not dialog.is_queued_for_deletion(): dialog.dismiss()
	if is_instance_valid(detail_window): detail_window.hide()
	if is_instance_valid(companion_window): companion_window.hide()
	if is_instance_valid(original_main_ui_controller) and original_main_ui_controller.has_method("close_stat_detail_window"):original_main_ui_controller.close_stat_detail_window()
	if workspace != null:
		workspace.hide()
	active_section = ""
	catalog_browser_active = false
	if lineage_inventory_ui != null:
		lineage_inventory_ui.hide_inventory()
	if lineage_side_ui != null:
		lineage_side_ui.hide_all()

func _hide_aux_panels() -> void:
	super._hide_aux_panels()
	_close_workspace()

## Moves the shared panels out of the workspace before it is cleared. Taking a
## panel out of the tree and back costs a whole pass over its nodes (PC: 19 ms
## for the 207 of the character panel, 15-20 ms for the 811 of the menu page),
## so a panel already outside the workspace stays where it is: the character
## panel in its own side UI until a window first mounts it. `keep_menu_page`
## leaves the page in the workspace, for the menu opened again.
func _park_shared_panels(keep_menu_page: bool=false) -> void:
	var shared: Array[Control] = [lineage_inventory_ui,lineage_side_ui.character_panel,utility_panel,map_panel,catalog_panel]
	if is_instance_valid(menu_page): shared.append(menu_page)
	for panel: Control in shared:
		if panel.get_parent() != $Root and panel.get_parent() != lineage_side_ui and not (keep_menu_page and panel == menu_page):
			panel.reparent($Root)
		panel.hide()
	var shell: Node2D=menu_original_shell.get("scene")
	if is_instance_valid(shell):
		if shell.get_parent()!=null and shell.get_parent()!=$Root:shell.reparent($Root,false)
		shell.hide()

func _open_window(section: String,title: String,description: String) -> void:
	# Window subtitles such as "원본523 확률·재료 조회 · 현재 강화 정책 보존" are
	# developer notes: release screens drop them (debug/twilight_dev_ui keep them).
	description = preload("res://scripts/ui/source523_item_identity.gd").screen_note(description)
	# Crash trail for the window's first seconds (523.607: the release APK
	# closed the moment the exchange was entered, 30 minutes into a run).
	FRAME_HITCH.arm_trail(WINDOW_TRAIL_SECONDS)
	FRAME_HITCH.trail("ui.open " + section)
	# The opened section on this frame's slow-frame record (exported as
	# hitch ui_trace "open.<section>").
	FRAME_HITCH.count_untrailed("ui.trace.open." + section)
	var shell_started: int = FRAME_HITCH.now()
	# Another window opens over the original bag; the bag stays open.
	if is_instance_valid(original_main_ui_controller):original_main_ui_controller.close_character()
	if is_instance_valid(original_main_ui_controller):original_main_ui_controller.close_npc_dialogue()
	if is_instance_valid(original_main_ui_controller):original_main_ui_controller.close_enhance_action()
	if is_instance_valid(original_main_ui_controller) and original_main_ui_controller.has_method("close_item_tooltip"):original_main_ui_controller.close_item_tooltip()
	if is_instance_valid(original_main_ui_controller):original_main_ui_controller.close_quest_controls()
	if is_instance_valid(original_main_ui_controller) and original_main_ui_controller.world_map_is_open():original_main_ui_controller.close_world_map()
	_presentation_transition()
	if active_section=="emblems" and section!="emblems": get_parent().growth.rerolls.clear()
	navigation_memory.enter(active_section,section)
	switching_workspace = true
	_hide_aux_panels()
	switching_workspace = false
	if section not in ["menu","emblems"] and is_instance_valid(original_main_ui_controller) and original_main_ui_controller.has_method("discard_parked_symbol"):
		original_main_ui_controller.discard_parked_symbol(true)
	# The menu opened again keeps its page where the last menu left it.
	var kept: Control=menu_page if section=="menu" and is_instance_valid(menu_page) and menu_page.get_parent()==workspace.content else null
	_park_shared_panels(kept!=null)
	workspace.clear(kept)
	workspace.open(section,title,description)
	# Content is mounted by the caller right after this returns.
	# Release builds: filtered once mounted, then re-read while shown (text a
	# panel sets after opening, user 2026-12-10 "개발화면 다 정리해").
	(func() -> void: preload("res://scripts/ui/release_screen_scrub.gd").scrub(workspace); preload("res://scripts/ui/release_screen_scrub.gd").watch(workspace)).call_deferred()
	active_section = section
	_sync_screen_focus()
	workspace.set_back_available(navigation_memory.has_history())
	call_deferred("_restore_navigation",section)
	# Closing the previous windows and showing the frame, without the content.
	FRAME_HITCH.detail("ui.open_shell", shell_started)

func _sync_screen_focus() -> void:
	if not is_instance_valid(screen_backdrop):return
	var shown: bool=is_instance_valid(workspace) and workspace.visible
	screen_backdrop.visible=shown
	if is_instance_valid(original_main_ui_controller) and is_instance_valid(menu_original_shell.get("scene")):
		original_main_ui_controller.sync_full_menu_header(shown and workspace.current_section == "menu")
	if not shown:return
	var browsing: bool=workspace.current_section not in ["inventory","quickbind","character","stats","warehouse","sell","dialogue"]
	screen_backdrop.color=Color(.015,.013,.01,.54 if browsing else .17)
	screen_backdrop.mouse_filter=Control.MOUSE_FILTER_STOP if browsing else Control.MOUSE_FILTER_IGNORE

func _presentation_transition() -> void:
	var audio: Node = get_tree().get_first_node_in_group("presentation_audio")
	if audio != null: audio.play_ui("transition")

func _restore_navigation(section: String) -> void:
	if workspace != null and workspace.visible and active_section == section:
		navigation_memory.restore(section,workspace.content)

func _go_back() -> void:
	if class_picker_initial: return
	if is_instance_valid(original_main_ui_controller) and original_main_ui_controller.has_method("cancel_refine_preview") and original_main_ui_controller.cancel_refine_preview(): return
	if is_instance_valid(companion_detail_view) and companion_detail_view.active and companion_detail_view.active_tab==1:
		companion_detail_view.select_tab(0)
		return
	if active_section == "option_awakening":
		if source_option_awakening_is_open() and original_main_ui_controller.feature_window("option_awakening").cancel_review():return
		if is_instance_valid(option_awakening_view) and option_awakening_view.cancel_review():return
	if active_section == "growth96" and is_instance_valid(growth96_view) and growth96_view.cancel_review():
		return
	var restore_card_details: bool = active_section == "option_awakening" and option_awakening_source_detail
	if active_section == "inventory" and lineage_inventory_ui.detail_active:
		lineage_inventory_ui.detail_active = false
		lineage_inventory_ui._reflow()
		return
	if active_section == "skills" and is_instance_valid(skills_view):
		var browser: Control = skills_view.cards.get_parent().get_parent()
		if browser.detail_only:
			open_skills()
			return
		if browser.detail_active:
			browser.detail_active = false
			browser.reflow()
			return
	if active_section in ["변신","마법인형","성물","아이템"] and catalog_details_active:
		_set_catalog_detail_view(false)
		return
	var previous: String = navigation_memory.back()
	if previous.is_empty() or previous == "dialogue":
		_close_workspace()
		return
	navigation_memory.returning = true
	_navigate(previous)
	if restore_card_details and CARD_RULES.CATEGORIES.has(previous):
		_set_catalog_detail_view(true)
	navigation_memory.returning = false
	if workspace != null:
		workspace.set_back_available(navigation_memory.has_history())

func open_class_selection(initial: bool = false) -> void:
	var account = preload("res://scripts/characters/account_store.gd")
	if not account.session.is_empty():
		var world: Node = get_parent()
		if world.has_method("return_to_character_lobby"): world.call("return_to_character_lobby")
		return
	# In the first session there is no class decision until the user confirms.
	if class_picker_initial:
		return
	_open_window("class_select","클래스 선택","13개 직업 · 주무기 · 스탯 · 대표 변신")
	var picker := ClassSelectUI.new()
	workspace.mount(picker)
	picker.configure(self,initial)
	class_picker_initial = initial
	class_picker_backdrop.visible = initial
	# Prevent moving or attacking before a starter class is committed.
	if initial:
		var actor: Node = get_parent().get_node_or_null("Player")
		if actor != null:
			actor.set_physics_process(false)
		workspace.move_to_front()

func complete_class_selection() -> void:
	class_picker_initial = false
	class_picker_backdrop.hide()
	var actor: Node = get_parent().get_node_or_null("Player")
	if actor != null:
		actor.set_physics_process(true)
	_close_workspace()

## TWILIGHT screens taken off the player's screens (user list 2026-11-21:
## #1 스킬 계열 전환, #5 불멸·파멸 가호, #6 혈맹 문장). Their saved state stays
## in the save file untouched; only the menu tiles and entries are gone.
## 사용자 결정 2026-12-05: 아이템 도감 ("아이템" catalog browser and its test
## grant tools) is removed the same way. The original 아이템 컬렉션 stays.
const MONSTERBOOK_RUNTIME := preload("res://scripts/monsterbook/monsterbook523_runtime.gd")
const RETIRED_SECTIONS: Array[String] = ["spell_groups","protection523","clan_emblem523","아이템"]

## The 요정's original Skill_All 속성 변경 (Btn_Property, user decision
## 2026-12-11 "원본처럼") and the 마법사's 디버프 (Btn_MagicMaster, 2026-12-31): the spell group conversion over the original
## GameClassSpellGroup / GameClassSpellGroupCostView rows. Its 전체 메뉴 tile
## stays retired (RETIRED_SECTIONS), so this is its only entry.
func open_spell_group_conversion() -> void:
	if get_parent().get("job_class") not in ["요정","마법사","투사"] or $Root.has_node("SpellGroupConversionView") or $Root.has_node("TwilightConfirmation"): return
	if is_instance_valid(original_main_ui_controller):
		var source = load("res://scripts/ui/original_ui/source_elf_property.gd").new()
		$Root.add_child(source)
		if source.configure(self,original_main_ui_controller._design_size): return
		source.free()
	_open_window("spell_groups",{"요정":"속성 변경","마법사":"디버프 변경"}.get(get_parent().job_class,"각성 선택"), "")
	var view=load("res://scripts/ui/spell_group_conversion_view.gd").new()
	view.configure(get_parent());workspace.mount(view)

func _navigate(section: String) -> void:
	if class_picker_initial:
		return
	if section in RETIRED_SECTIONS:
		return
	match section:
		"card_fusion": open_card_fusion(card_fusion_return_category)
		"option_awakening":
			if not option_awakening_snapshot.is_empty():
				option_awakening_open_requested.emit(str(option_awakening_snapshot.get("category", "")), str(option_awakening_snapshot.get("target_id", "")))
		"weapon_mastery": open_weapon_mastery()
		"protection523": open_protection523()
		"equipment_collections": open_equipment_collections()
		"growth96": open_growth96()
		"combinations": open_combinations()
		"totems": open_totems()
		"card_collections": open_normal_card_collections(normal_card_collection_category,normal_card_collection_focus)
		"monsterbook523": open_monsterbook523()
		"emblems", "guardians": open_growth(section)
		"half_elixir": open_half_elixir()
		"skill_card523": open_skill_cards()
		"card_swap523": open_card_change()
		"quick_change523": open_quick_cards("quick_change","빠른 변신","ChangeQuick_All")
		"quick_summon523": open_quick_cards("quick_summon","빠른 소환","SummonQuick_All")
		"domination_stone": open_domination_stone()
		"status_board": open_status_board()
		"clan_emblem523": open_clan_emblem523()
		"clan523": open_clan523()
		"clan_manage523": open_clan_manage523()
		"content523": open_escaros523()
		"field_activities523": open_content523()
		"titles": open_titles523()
		"expedition", "doll_explore": open_doll_explore()
		"class_select": open_class_selection()
		"inventory": inventory_pressed.emit()
		"character": open_character()
		"skills": open_skills()
		"spell_groups": open_spell_group_conversion()
		"promo_code": open_promo_code()
		"quests": open_quests()
		"shop": open_shop()
		"exchange": open_frozen_exchange()
		"npc_shop": open_npc_shop()
		"teleport": open_npc_teleport()
		"memory_places": get_parent().growth.travel.open()
		"source_dungeons": open_source_dungeons()
		"map": toggle_map()
		"menu": toggle_menu()
		"death523": get_parent().death_recovery.open_ui()
		"settings": open_settings_info()
		"restart": _request_character_restart()
		"save": save_now()
		"save_export": export_save_copy()
		"auto": open_schedule()
		"attendance": open_attendance()
		"post": open_post()
		"pass": open_pass()
		"pvp_book": open_pvp_book()
		"ranking": open_ranking()
		"log": open_combat_log()
		"ai_users": open_ai_users()
		"siege523": open_siege523()
		"enhance": _open_enhance_chooser()
		"warehouse": open_warehouse()
		"crafting": open_crafting()
		"equipment523": equipment523_open_requested.emit()
		"bless_refine523": open_bless_refine523()
		"refine523": open_refine523()
		"forge523": open_forge()
		"sell": open_item_sell()
		_: open_catalog(section)

## 저장 (전체 메뉴, user list 2026-11-21 #18): the existing manual save (the
## same save_pressed as 설정 > 세부 설정 "지금 저장"); the menu stays open.
func save_now() -> void:
	save_pressed.emit()

## 메뉴 → 세이브 내보내기 (진단용, 2026-12-08): a read-only copy of the
## committed save into Download/TWILIGHT; the save itself is never written.
func export_save_copy(publisher: Callable = Callable(), android: bool = OS.has_feature("android")) -> Dictionary:
	var host: Node = get_parent()
	var path: String = str(host.call("save_path")) if host != null and host.has_method("save_path") else ""
	var exporter: Script = preload("res://scripts/boot/save_copy_export.gd")
	if path.is_empty(): path = exporter.SAVE_PATH
	var result: Dictionary = exporter.export_copy(path, publisher, android) if publisher.is_valid() else exporter.export_copy(path, Callable(exporter.DOWNLOADS, "publish"), android)
	show_message(str(result.message))
	return result

func original_world_name_font() -> FontFile:
	if not is_instance_valid(original_main_ui_controller) or not original_main_ui_controller.has_method("original_font"):
		return null
	return original_main_ui_controller.original_font("Font/font_B.ttf")

## The mounted UI pack the overhead HP bar takes its pictures from.
func original_overhead_pack() -> RefCounted:
	return original_main_ui_controller.get("_pack") if is_instance_valid(original_main_ui_controller) else null

func original_item_name_font() -> FontFile:
	return original_world_name_font()

func _request_character_restart() -> void:
	var world := get_parent()
	confirm_source_action("재시작", "현재 캐릭터를 저장하고 캐릭터 선택 화면으로 돌아갑니다.", "재시작", func(_amount: int) -> void:
		world.return_to_character_lobby())

func confirm_awakening_action(title: String, body: String, action: String, callback: Callable) -> Control:
	return confirm_source_action(title,body,action,callback)

func confirm_crafting_action(title: String, body: String, action: String, callback: Callable) -> Control:
	return confirm_source_action(title,body,action,callback)

func confirm_item_collection_registration(title: String, body: String, callback: Callable) -> Control:
	return confirm_source_action(title,body,"등록",callback,true)

func confirm_source_action(title: String, body: String, action: String, callback: Callable, original_only: bool=false) -> Control:
	if $Root.get_node_or_null("TwilightConfirmation") != null: return null
	var dialog: Control = original_review(title,body,callback)
	if dialog != null: return dialog
	if original_only or requires_original_inventory_ui():
		_report_original_window_unavailable(title,{"ok":false,"code":"source_action_review_unavailable"})
		return null
	return _local_review(title,body,action,callback,0)

## The original UI's checked Common_MessageBox review (null without it); its
## 확인 calls `callback(1)`. No modal guard: confirm_source_action has it.
func original_review(title: String, body: String, callback: Callable) -> Control:
	if not is_instance_valid(original_main_ui_controller) or not original_main_ui_controller.has_method("awakening_review"): return null
	if pointer_transfer != null: pointer_transfer.cancel()
	var identity := preload("res://scripts/ui/source523_item_identity.gd")
	return original_main_ui_controller.awakening_review($Root,identity.clean_message(title),identity.clean_message(body),callback)

## Legacy callers include the inventory-use owners. Keep them outside the
## startup producer dependency graph. With the original UI a count (maximum
## above 1) opens the original keypad (Common_Calculator) and then the
## original review (Common_MessageBox); a maximum of 1 and a payment row
## open the review directly (count 1). The price stays in the body text: the
## original two-button box has no payment picture, so a caller's button icon
## is not drawn there. Without the original UI: the TWILIGHT dialog.
## `counted(count) -> String` is the box text once the count is chosen (the
## TWILIGHT dialog's body asks for the count beside its SpinBox; the box comes
## after the keypad, so it names the chosen count instead).
func confirm_action(title: String, body: String, action: String, callback: Callable, maximum: int = 0, payment_icon: bool = false, counted: Callable = Callable()) -> Control:
	if not is_instance_valid(original_main_ui_controller) or not original_main_ui_controller.has_method("awakening_review"):
		return _local_review(title,body,action,callback,maximum)
	var release_text=preload("res://scripts/ui/release_text.gd")
	var shown_title: String=release_text.line(title)
	if not (maximum > 0 or payment_icon): return confirm_source_action(shown_title,release_text.body(body),action,callback)
	# The TWILIGHT dialog's title fallback: never an empty title.
	if shown_title.is_empty(): shown_title=title.replace("TWILIGHT", "").strip_edges()
	if maximum > 1: return _original_quantity_review(shown_title,release_text.body(body),callback,maximum,func(count: int) -> String: return release_text.body(QuantityReview.counted_body(body,counted,count)))
	if maximum == 1: return confirm_source_action(shown_title,release_text.body(QuantityReview.counted_body(body,counted,1)),action,callback)
	return confirm_source_action(shown_title,release_text.body(body),action,callback)

func _original_quantity_review(title: String, body: String, callback: Callable, maximum: int, counted: Callable) -> Control:
	for open_dialog: Node in $Root.get_children():
		if open_dialog.name == "TwilightConfirmation" and not open_dialog.is_queued_for_deletion(): return open_dialog
	if pointer_transfer != null: pointer_transfer.cancel()
	var dialog: Control = QuantityReview.new()
	$Root.add_child(dialog)
	var opened: Dictionary = dialog.open(self,title,body,maximum,callback,counted)
	if opened.get("handled",false): return dialog
	dialog.name = "CancelledConfirmation"
	dialog.queue_free()
	_report_original_window_unavailable(title,opened)
	return null

func _local_review(title: String, body: String, action: String, callback: Callable, maximum: int) -> Control:
	for dialog: Node in $Root.get_children():
		if dialog.name == "TwilightConfirmation" and not dialog.is_queued_for_deletion(): return dialog
	if pointer_transfer != null: pointer_transfer.cancel()
	var dialog := preload("res://scripts/ui/renewal_confirmation.gd").new()
	$Root.add_child(dialog)
	# Internal item keys (" · 원본#N", "@@@id") never reach the screen.
	var identity := preload("res://scripts/ui/source523_item_identity.gd")
	dialog.configure(identity.clean_message(title),identity.clean_message(body),action,callback,maximum)
	return dialog

func _on_lineage_side_action(action_id: String) -> void:
	if action_id == "promo_code":
		if is_instance_valid(lineage_side_ui):lineage_side_ui.hide_all()
		open_promo_code()
		return
	if action_id == "quests":
		if is_instance_valid(lineage_side_ui):
			lineage_side_ui.hide_all()
		open_quests()
		return
	super._on_lineage_side_action(action_id)


func open_promo_code() -> void:
	_open_window("promo_code", "쿠폰 코드", "코드 입력 · 보상 지급")
	# The original 523 쿠폰 field is in 설정 > 정보 (Option_Tab_Info Coupon,
	# the same World.redeem_promo_code); the TWILIGHT page without the pack.
	if _open_original_feature("options",["info"]):return
	var view = preload("res://scripts/ui/promo_code_view.gd").new()
	workspace.mount(view)
	view.configure(get_parent())

func open_quests() -> void:
	# The original Quest_All window first (user policy: original windows
	# first). It reads the resident text model (quest_service.text_page) and
	# accepts through the same World claim. Without the pack the text list.
	if is_instance_valid(original_main_ui_controller) and original_main_ui_controller.has_method("quest_window_is_open") and original_main_ui_controller.quest_window_is_open():
		original_main_ui_controller.refresh_quest_window()
		return
	if active_section=="quests" and is_instance_valid(quest_view) and not quest_view.is_queued_for_deletion() and workspace.visible:
		quest_view.refresh()
		return
	if is_instance_valid(original_main_ui_controller) and original_main_ui_controller.has_method("try_open_quest_window"):
		_open_window("quests", "퀘스트", "목록 · 수락 · 완료")
		quest_view = null
		var native: Dictionary=original_main_ui_controller.try_open_quest_window(get_parent(),func(quest_id: String) -> void: quest_complete_requested.emit(quest_id))
		original_main_ui_status["quest_window"]=native
		if native.get("handled",false) and native.get("ok",false):
			if pointer_transfer!=null:pointer_transfer.cancel()
			workspace.hide()
			_sync_screen_focus()
			return
	if is_instance_valid(original_main_ui_controller) and original_main_ui_controller.has_method("close_quest_window"):
		original_main_ui_controller.close_quest_window()
	_open_window("quests", "퀘스트", "목록 · 수락 · 완료")
	quest_view = null
	_open_quest_browser()

func _open_quest_browser() -> void:
	var view = _window_script("res://scripts/ui/renewal_quests.gd").new()
	workspace.mount(view)
	view.configure(get_parent())
	view.claim_requested.connect(func(quest_id: String) -> void:
		quest_complete_requested.emit(quest_id))
	quest_view = view

func refresh_quests() -> void:
	# Cheap on kills/pickups. Rebuild only the currently open quest page,
	# at most once per frame regardless of the number of events.
	if is_instance_valid(original_main_ui_controller) and original_main_ui_controller.has_method("quest_window_is_open") and original_main_ui_controller.quest_window_is_open():
		if not quest_refresh_pending:
			quest_refresh_pending=true
			call_deferred("_refresh_quests_deferred",quest_refresh_generation)
		return
	if active_section != "quests" or not is_instance_valid(quest_view) or quest_view.is_queued_for_deletion():
		return
	if quest_refresh_pending:
		return
	quest_refresh_pending = true
	call_deferred("_refresh_quests_deferred",quest_refresh_generation)

func _refresh_quests_deferred(generation: int = -1) -> void:
	if generation >= 0 and generation != quest_refresh_generation:return
	quest_refresh_pending = false
	if is_instance_valid(original_main_ui_controller) and original_main_ui_controller.has_method("quest_window_is_open") and original_main_ui_controller.quest_window_is_open():
		original_main_ui_status["quest_window"]=original_main_ui_controller.refresh_quest_window()
		return
	if active_section == "quests" and is_instance_valid(quest_view) and not quest_view.is_queued_for_deletion():
		quest_view.call("refresh")


func open_shop() -> void:
	_open_window("shop","상점","")
	var shop = _window_script("res://scripts/ui/renewal_shop.gd").new()
	workspace.mount(shop)
	shop.configure(self)
	shop_view = shop
	# The original 523 shop window shows the market; the existing panel keeps
	# quotes, confirmation, payment and the order box.
	var native: Dictionary=original_main_ui_bind_problem
	if is_instance_valid(original_main_ui_controller) and original_main_ui_controller.has_method("can_open_shop_window") and original_main_ui_controller.can_open_shop_window() and shop.has_method("_open_source523"):
		if original_main_ui_controller.has_method("prepare_shop_window"): original_main_ui_controller.prepare_shop_window(shop._open_source523.bind(true))
		else: shop.call("_open_source523", true)
		var panel: Variant=shop.get("source523_panel")
		if panel is Control and is_instance_valid(panel):
			native=original_main_ui_controller.try_open_shop_window(panel)
			original_main_ui_status["shop_window"]=native
			if native.get("handled",false):
				if pointer_transfer!=null:pointer_transfer.cancel()
				workspace.hide()
				_sync_screen_focus()
				return
	_hold_original_inventory_window("상점",native)

## Saving or buying a captured listing is never an ordinary menu fallback.
func open_frozen_exchange() -> void:
	_open_window("exchange","TWILIGHT 거래소","")
	if _open_original_feature("trade"):return
	var notice:=Label.new()
	notice.name="LocalTradeUnavailable"
	notice.text="원본 거래소 화면과 아이템 자료가 설치되면 이용할 수 있습니다."
	notice.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	workspace.mount(notice)

func open_npc_shop(npc_id: String = "") -> void:
	var phase: int = Time.get_ticks_usec()
	_open_window("npc_shop","잡화 상인","")
	shop_view = null
	phase = FRAME_HITCH.detail_next("store.open_window", phase)
	var native: Dictionary = original_main_ui_bind_problem
	if is_instance_valid(original_main_ui_controller) and original_main_ui_controller.has_method("try_open_store_window"):
		native = original_main_ui_controller.try_open_store_window(npc_id)
		phase = FRAME_HITCH.detail_next("store.native_window", phase)
		original_main_ui_status["store_window"] = native
		if native.get("handled",false):
			if pointer_transfer != null: pointer_transfer.cancel()
			workspace.hide()
			_sync_screen_focus()
			if original_main_ui_controller.store_window_is_open() and original_main_ui_controller.store_window().sells(): AUTO_SALE_QUESTION.window_opened(self)
			return
	# The TWILIGHT shop panel is built only when the original store window
	# did not open (it was built and hidden on every original store visit).
	var shop = _window_script("res://scripts/ui/renewal_shop.gd").new()
	workspace.mount(shop)
	shop.configure(self,true)
	shop_view = shop
	FRAME_HITCH.detail_next("store.fallback_panel", phase)
	_hold_original_inventory_window("상점",native)

func refresh_shop() -> void:
	if active_section in ["shop","npc_shop"] and is_instance_valid(shop_view): shop_view.refresh_balances()
	if is_instance_valid(original_main_ui_controller) and original_main_ui_controller.has_method("refresh_store_window"): original_main_ui_controller.refresh_store_window()

func refresh_service() -> void:
	if active_section in ["warehouse","sell"] and is_instance_valid(transaction_view) and transaction_view.is_visible_in_tree():
		transaction_view._refresh()
	if is_instance_valid(original_main_ui_controller) and original_main_ui_controller.has_method("refresh_storage_window"): original_main_ui_controller.refresh_storage_window()

func open_warehouse() -> void:
	var world: Node = get_parent()
	if is_instance_valid(world) and world.has_method("_warehouse_transfer"):
		preload("res://scripts/loot/current523_native_stack.gd").fold_warehouse(world)
	_open_window("warehouse","창고지기","아이템 보관/찾기 · 개별 강화 상태 보존")
	var screen = _window_script("res://scripts/ui/renewal_warehouse.gd").new()
	workspace.mount(screen)
	screen.configure(self,false)
	transaction_view = screen
	var native: Dictionary = original_main_ui_bind_problem
	if is_instance_valid(original_main_ui_controller) and original_main_ui_controller.has_method("try_open_storage_window"):
		native = original_main_ui_controller.try_open_storage_window(screen)
		original_main_ui_status["storage_window"] = native
		if native.get("handled",false):
			if pointer_transfer != null: pointer_transfer.cancel()
			workspace.hide()
			_sync_screen_focus()
			return
	if _hold_original_inventory_window("창고",native):return
	screen._refresh()
	show_companion_bag()

func open_npc_teleport() -> void:
	# Travel is the original 523 teleport window only (#1399: the TWILIGHT
	# 지역 이동 window and its own prices are removed). Without it nothing opens.
	_open_window("teleport","텔레포트 안내인","원본 523 순간이동")
	var native: Dictionary = original_main_ui_bind_problem
	if is_instance_valid(original_main_ui_controller) and original_main_ui_controller.has_method("try_open_teleport_window"):
		native = original_main_ui_controller.try_open_teleport_window(get_parent())
		original_main_ui_status["teleport_window"] = native
		if native.get("handled",false):
			if pointer_transfer != null: pointer_transfer.cancel()
			workspace.hide()
			_sync_screen_focus()
			return
	_close_workspace()
	_report_original_window_unavailable("지역 이동",native)

func open_hadin_from_map() -> Dictionary:
	if not is_instance_valid(original_main_ui_controller):return {"ok":false,"code":"source_hadin_window_unavailable"}
	var result: Dictionary=original_main_ui_controller.try_open_teleport_window(get_parent(),true)
	original_main_ui_status["teleport_window"]=result
	if not result.get("handled",false):show_message("하딘의 텔레포트 자료를 사용할 수 없습니다.")
	return result

func open_crafting(recipe_id: String = "") -> void:
	if not recipe_id.is_empty():
		CraftUI.pending_focus = recipe_id
		CraftUI.last_focus = {}
	_open_window("crafting","제작 장인","재료와 비용을 확인하고 제작합니다")
	if _open_original_production(): return
	if _hold_original_inventory_window("제작",original_main_ui_status.get("production_window",original_main_ui_bind_problem)):
		CraftUI.pending_focus=""
		return
	var screen := CraftUI.new()
	workspace.mount(screen)
	screen.configure(self)

## A committed craft names its result in a notice and a log line. The original
## 제작 window shows the result itself, after its bar: until then it keeps both.
func _craft_report_held(text: String, notice: bool) -> bool:
	return text.begins_with("제작 ") and is_instance_valid(original_main_ui_controller) and original_main_ui_controller.production_window_is_open() and original_main_ui_controller.production_window().hold_craft_report(text,notice)

func finish_crafting_transaction() -> void:
	# The mounted production window was refreshed with the new inventory.
	if is_instance_valid(original_main_ui_controller) and original_main_ui_controller.production_window_is_open(): return
	# So does a window that crafts on a page of its own (엘릭서 제조).
	if is_instance_valid(original_main_ui_controller) and original_main_ui_controller.has_method("crafts_in_place") and original_main_ui_controller.crafts_in_place(): return
	open_crafting()

## The offline crafting board keeps its existing spellbook flow. The
## selected original pack needs its own GachaCraft screen for this route.
func open_gacha_craft523(book_id: int = 0, book_uid: String = "") -> bool:
	if requires_original_inventory_ui():
		# The original 비법서 제작 window (UI/ComposeScene.csb,
		# source_main_gacha_craft_window) for the used bag stack.
		if book_id > 0 and _open_original_feature("gacha_craft",[book_id,book_uid]):
			return true
		if not original_main_ui_status.has("gacha_craft_window"):original_main_ui_status["gacha_craft_window"]={"ok":false,"code":"source_gacha_craft_window_unavailable"}
		show_message("비법서 제작 원본 화면이 연결되지 않았습니다. 비법서는 그대로 보관됩니다.")
		return false
	_open_window("crafting","제작 장인","비법서 제작")
	var screen := CraftUI.new()
	workspace.mount(screen)
	screen.configure(self,true)
	screen.show_gacha_books(book_id,book_uid)
	return true

## The original 523 ProductionScene over the existing recipe owner.
func _open_original_production() -> bool:
	if not is_instance_valid(original_main_ui_controller) or not original_main_ui_controller.has_method("try_open_production_window"): return false
	var target: String = CraftUI.pending_focus
	var native: Dictionary = original_main_ui_controller.try_open_production_window(get_parent(),target,true)
	original_main_ui_status["production_window"] = native
	_production_bag = _bag_seen()
	if not native.get("handled",false):return false
	if pointer_transfer != null: pointer_transfer.cancel()
	workspace.hide()
	_sync_screen_focus()
	if not target.is_empty():
		CraftUI.pending_focus = ""
		CraftUI.last_focus = {"recipe_id":target,"focused":native.get("ok",false) and native.get("selected","")==target}
	return true

## Keep world/gameplay publication synchronous. Only coalesce the lineage
## bag's row/detail rebuild while its two input snapshots are being supplied.
func publish_committed_ticket_hud(publish: Callable) -> void:
	var bag := lineage_inventory_ui
	if is_instance_valid(bag): bag.begin_state_publish()
	publish.call()
	if is_instance_valid(bag): bag.end_state_publish()

## A craft (or any bag change) refreshes the open original 제작 window.
func refresh_inventory(items: Dictionary) -> void:
	super.refresh_inventory(items)
	_refresh_open_production()

func _refresh_open_production() -> void:
	if is_instance_valid(original_main_ui_controller) and original_main_ui_controller.has_method("production_window_is_open") and original_main_ui_controller.production_window_is_open():
		original_main_ui_status["production_window"] = original_main_ui_controller.refresh_production_window()
		_production_bag = _bag_seen()

## The running world changes the bag behind an open 제작 or 창고 window (습득,
## AUTO 물약, 오프라인 보상). Both then show the new amounts, in place and at most
## twice a second. Of worn arrows only having some counts: every shot takes one.
const BAG_FOLLOW_SECONDS: float = 0.5
var _bag_follow_queued: bool = false
## The bag as 제작 last read it (창고 keeps its own).
var _production_bag: Dictionary = {}

## Only a recipe that shows the adena held follows it.
func _production_gold_moved() -> bool:
	var shown: int = original_main_ui_controller.production_window().shown_gold
	return shown >= 0 and get_parent().get("gold") != shown

func _follows_bag() -> bool:
	return is_instance_valid(original_main_ui_controller) and original_main_ui_controller.has_method("storage_window_is_open") \
		and (original_main_ui_controller.production_window_is_open() or original_main_ui_controller.storage_window_is_open())

func _follow_bag_later() -> void:
	if _bag_follow_queued or not is_inside_tree() or not _follows_bag(): return
	_bag_follow_queued = true
	get_tree().create_timer(BAG_FOLLOW_SECONDS).timeout.connect(_follow_bag)

func _bag_seen() -> Dictionary:
	var bag: Variant = get_parent().get("inventory") if get_parent() != null else null
	var seen: Dictionary = bag.duplicate() if bag is Dictionary else {}
	var arrows: String = str(character_state.get("weapon_ammo", ""))
	if seen.has(arrows): seen[arrows] = -1 if int(seen[arrows]) > 0 else 0
	seen[0] = hash(character_state.get("item_locks", {})) # A locked material is not offered.
	return seen

func _follow_bag() -> void:
	_bag_follow_queued = false
	if not _follows_bag(): return
	var seen: Dictionary = _bag_seen()
	if original_main_ui_controller.production_window_is_open() and (seen != _production_bag or _production_gold_moved()):
		original_main_ui_status["production_window"] = original_main_ui_controller.follow_production_bag()
		_production_bag = seen
	# A line under the finger keeps what it shows until the finger is up.
	if not original_main_ui_controller.follow_storage_bag(seen): _follow_bag_later()

func _refresh_inventory_notice() -> void:
	if is_instance_valid(original_main_ui_controller):original_main_ui_controller.refresh_inventory_notice()

func note_bag_return(item_name: String, quantity: int, physical_id: String) -> void:
	if is_instance_valid(lineage_inventory_ui):
		lineage_inventory_ui.note_bag_return(item_name,quantity,physical_id)

func note_bag_acquisition(item_name: String, source_class: int) -> void:
	if is_instance_valid(lineage_inventory_ui):
		lineage_inventory_ui.note_bag_acquisition(item_name,source_class)

## Kept only for this character session. No ownership or save changes.
var system_loot: Array[Dictionary] = []
var _notice_fifo: Array[Dictionary] = []
var _notice_left := 0.0
const LootSource = preload("res://scripts/resources/current523_definition_rows.gd")
const LootText = preload("res://scripts/loot/loot_pickup_controller.gd")
const LootIdentity = preload("res://scripts/ui/source523_item_identity.gd")

func _received_items(receipts: Array[Dictionary]) -> void:
	if not is_instance_valid(original_main_ui_controller): return
	var changed := false
	for receipt: Dictionary in receipts:
		var grade := int(LootSource.row("ItemClass", int(receipt.id)).get("GradeID",0))
		# Restrict to the four item grades, not special grades with larger IDs.
		if GRADE_COLORS.row(grade).get("Name","") not in ["Grade4","Grade5","Grade6","Grade7"]: continue
		var palette := GRADE_COLORS.color_info({"source_grade_id":grade})
		if not palette.get("ok",false): continue
		const NativeStack = preload("res://scripts/loot/current523_native_stack.gd")
		var label := LootIdentity.display_name(receipt.record, receipt.name)
		label = "%s%s%s" % ["+%d " % receipt.enchant if receipt.enchant>0 else "",
			NativeStack.REWARD_BLESSING.get(receipt.bless_raw,""),label]
		var row := {"id":receipt.id, "amount":receipt.amount, "grade":grade,
			"text":LootText.acquire_text(label, receipt.amount), "color":palette.color}
		system_loot.append(row)
		if system_loot.size() > 120: system_loot.pop_front()
		_notice_fifo.append(row)
		# Keep the same bounded history as the log. Only one passive
		# notice is drawn, even when several different items arrive at once.
		if _notice_fifo.size() > 120: _notice_fifo.pop_front()
		changed = true
	if not changed: return
	_update_system_lines()
	if _notice_left <= 0.0: _tick_system_loot(0.0)

func _update_system_lines() -> void:
	if active_section != "log" or not is_instance_valid(original_main_ui_controller): return
	var window: Variant = original_main_ui_controller.feature_window("combat_log")
	if window != null and window.is_open(): window.update_lines()

func _tick_system_loot(delta: float) -> void:
	# Chat can receive a committed grant during BM_Gacha. Hold its visual
	# until the reel (including a chain of physical retries) releases input.
	if original_gacha_reveal_open() or _alchemy_revealing() or _enhancement_revealing(): return
	_notice_left -= delta
	if _notice_left > 0.0: return
	if not is_instance_valid(original_main_ui_controller): return
	if _notice_fifo.is_empty():
		original_main_ui_controller.hide_loot_notice()
		return
	var row: Dictionary = _notice_fifo.pop_front()
	original_main_ui_controller.show_loot_notice(row.text, row.color)
	_notice_left = 1.8 if _notice_fifo.is_empty() else 0.65

## A 연금 result is on its way to the player: nothing else may tell it first.
func _alchemy_revealing() -> bool:
	if not is_instance_valid(original_main_ui_controller) or not original_main_ui_controller.has_method("refine_window"): return false
	var window: Variant = original_main_ui_controller.refine_window()
	return window != null and window.revealing()

## What a 강화 roll writes to the log, held while its result is still unseen.
var _enhancement_told: Array[Callable] = []

func after_enhancement_reveal(tell: Callable) -> void:
	_enhancement_told.append(tell)
	_tell_enhancement()

func _tell_enhancement() -> void:
	if _enhancement_revealing(): return
	var told: Array[Callable] = _enhancement_told
	_enhancement_told = []
	for tell: Callable in told: tell.call()

func _enhancement_revealing() -> bool:
	var window: Variant = _original_enchant_window()
	return window != null and window.revealing()

func reset_inventory_notice() -> void:
	system_loot.clear()
	_notice_fifo.clear()
	_notice_left = 0.0
	if is_instance_valid(original_main_ui_controller): original_main_ui_controller.hide_loot_notice()
	_update_system_lines()
	if is_instance_valid(lineage_inventory_ui):lineage_inventory_ui.reset_new_items_notice()
	_fresh_collection_rows.card.clear()
	_fresh_collection_rows.item.clear()
	_collection_notice_generation += 1
	_collection_notices.clear()
	_collection_notice_active = false
	if is_instance_valid(original_main_ui_controller): original_main_ui_controller.clear_collection_notice()

func open_patch523_equipment_info(scroll_id: String = "", scroll_uid: String = "") -> void:
	if not scroll_id.is_empty() and _hold_original_inventory_window("장비 강화",original_main_ui_bind_problem):return
	_open_window("patch523_equipment", "원본 장비 강화 정보", "원본523 확률·재료 조회 · 현재 강화 정책 보존")
	var screen = _window_script("res://scripts/ui/patch523_equipment_info.gd").new()
	workspace.mount(screen)
	screen.configure(self,scroll_id,scroll_uid)

func open_item_sell(npc_id: String="") -> void:
	if requires_original_inventory_ui():
		if not npc_id.is_empty():open_npc_shop(npc_id)
		else:show_message("아이템 판매는 가까운 잡화상인이나 아이템 매입 상인에게서 할 수 있습니다.")
		return
	_open_window("sell","아이템 매입","아이템 검색 · 강화 장비 ID 확인 · 판매")
	var screen = _window_script("res://scripts/ui/renewal_sell.gd").new()
	workspace.mount(screen)
	screen.configure(self)
	transaction_view = screen
	show_companion_bag()
	AUTO_SALE_QUESTION.window_opened(self)

func open_inventory_automation_settings(mode: String, ask: bool = true) -> void:
	_open_window("inventory_automation","자동 정비","자동으로 보관하거나 판매할 아이템")
	var screen := preload("res://scripts/ui/inventory_automation_settings.gd").new()
	workspace.mount(screen)
	screen.configure(self,mode)
	transaction_view = screen
	if ask: AUTO_SALE_QUESTION.window_opened(self)

func open_equipment_category_settings(selector_id: int = 45011) -> void:
	_open_window("equipment_category","장비 범주 선택","가지고 있는 장비만 · 미리 보기 후 확인")
	var screen := preload("res://scripts/ui/equipment_category_settings.gd").new()
	workspace.mount(screen)
	screen.configure(self,selector_id)
	transaction_view = screen

func _companion(section: String,title: String) -> PanelContainer:
	if not is_instance_valid(companion_window):
		companion_window = RenewalWindowScript.new()
		$Root.add_child(companion_window)
		companion_window.bind_source_chrome(_source_chrome,_source_chrome_theme)
		companion_window.z_index = 155
		companion_window.closed.connect(func() -> void:
			pointer_transfer.cancel()
			companion_window.hide())
	# Return reusable panels to Root before clearing a previous companion view.
	for panel: Control in [lineage_inventory_ui,lineage_side_ui.character_panel]:
		if companion_window.content.is_ancestor_of(panel): panel.reparent($Root); panel.hide()
	companion_window.clear()
	companion_window.open(section,title,"")
	return companion_window

func show_companion_bag() -> void:
	if requires_original_inventory_ui():
		return
	var window: PanelContainer = _companion("inventory","가방")
	window.mount(lineage_inventory_ui)
	lineage_inventory_ui.show()
	lineage_inventory_ui.show_inventory()

func show_companion_equipment() -> void:
	var window: PanelContainer = _companion("character","장비")
	window.mount(lineage_side_ui.character_panel)
	lineage_side_ui.bind_item_art(self)
	lineage_side_ui.show_character(character_state)
	lineage_side_ui.mount_window_header(window)

func open_npc_dialogue(npc_id: String) -> void:
	_open_window("dialogue","","")
	var screen = _window_script("res://scripts/ui/renewal_dialogue.gd").new()
	workspace.mount(screen)
	screen.source_dialogue_resolved.connect(_on_source_npc_dialogue_resolved.bind(screen))
	screen.configure(self,npc_id)

func _on_source_npc_dialogue_resolved(resolved: Dictionary, owner: Control) -> void:
	if active_section!="dialogue" or not is_instance_valid(owner) or owner.is_queued_for_deletion() or not workspace.content.is_ancestor_of(owner):return
	_original_npc_dialogue_owner=weakref(owner)
	# Only the original NpcDialogue_All window presents NPC talk.
	var native: Dictionary={"ok":false,"handled":false,"code":"source_npc_dialogue_original_view_not_available"}
	if not resolved.get("ok",false):native={"ok":false,"handled":false,"code":"source_npc_dialogue_not_resolved","reason":str(resolved.get("reason",""))}
	elif is_instance_valid(original_main_ui_controller):native=original_main_ui_controller.try_open_npc_dialogue(owner,resolved)
	original_main_ui_status["npc_dialogue"]=native
	if native.get("handled",false):
		if pointer_transfer!=null:pointer_transfer.cancel()
		workspace.hide()
	else:
		show_message(str(resolved.get("reason","")) if not resolved.get("ok",false) else "원본 NPC 대화창을 열 수 없습니다 · "+str(native.get("code","")))
		_close_workspace()
	_sync_screen_focus()

## Heavy settings sections are foldouts built on first open; tests and tools
## that inspect them pass expand_all = true.
## The original 523 설정 window (source_main_option_window, Option_All) first;
## original=false (its 세부 설정) or no UI pack opens the TWILIGHT settings.
func open_settings_info(expand_all: bool = false, original: bool = true) -> void:
	_open_window("settings","설정","오디오 · HUD · 로컬 저장 및 불러오기")
	if original and not expand_all and _open_original_feature("options"):return
	var options = load("res://scripts/ui/renewal_settings.gd").new()
	workspace.mount(options)
	options.configure(self)
	if expand_all: options.expand_all()

## The original 523 스케줄 window (source_main_schedule_window) over the
## existing 자동사냥 지역 feature; the TWILIGHT 자동사냥 panel when not handled.
## The original 523 출석체크 window (source_main_attendance_window over the
## existing attendance feature). Without the original UI pack or definition
## pack it only says what is missing.
func open_attendance() -> void:
	_open_window("attendance","출석체크","")
	if _open_original_feature("attendance"):return
	var native: Dictionary=original_main_ui_status.get("attendance_window",{})
	var reason: String=str(native.get("error",""))
	var note := UI.label(preload("res://scripts/ui/source523_item_identity.gd").screen_text("출석체크는 원본 523 UI 팩(ui51 이상)과 원본 정의 ZIP이 필요합니다."+("\n"+reason if not reason.is_empty() else "")),14,UI.TEXT)
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	workspace.mount(note)

## The original 523 우편 window (source_main_post_window over the offline
## mailbox). Without the original UI pack it only says what is missing.
func open_post() -> void:
	_open_window("post","우편함","")
	if _open_original_feature("post"):return
	var native: Dictionary=original_main_ui_status.get("post_window",{})
	var reason: String=str(native.get("error",""))
	var note := UI.label(preload("res://scripts/ui/source523_item_identity.gd").screen_text("우편함은 원본 523 UI 팩(ui51 이상)과 원본 정의 ZIP이 필요합니다."+("\n"+reason if not reason.is_empty() else "")),14,UI.TEXT)
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	workspace.mount(note)

## The original 523 패스 window (source_main_pass_window over the existing
## pass feature). Without the original UI pack it only says what is missing.
func open_pass() -> void:
	_open_window("pass","패스","")
	if _open_original_feature("pass"):return
	var native: Dictionary=original_main_ui_status.get("pass_window",{})
	var reason: String=str(native.get("error",""))
	var note := UI.label(preload("res://scripts/ui/source523_item_identity.gd").screen_text("패스는 원본 523 UI 팩(ui51 이상)과 원본 정의 ZIP이 필요합니다."+("\n"+reason if not reason.is_empty() else "")),14,UI.TEXT)
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	workspace.mount(note)

## The original 523 PvP 도감 window (source_main_pvp_book_window over the AI
## users' PvP records). Without the original UI pack it only says so.
func open_pvp_book() -> void:
	_open_window("pvp_book","PvP 도감","")
	if _open_original_feature("pvp_book"):return
	var native: Dictionary=original_main_ui_status.get("pvp_book_window",{})
	var reason: String=str(native.get("error",""))
	var note := UI.label(preload("res://scripts/ui/source523_item_identity.gd").screen_text("PvP 도감은 원본 523 UI 팩(ui51 이상)이 필요합니다."+("\n"+reason if not reason.is_empty() else "")),14,UI.TEXT)
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	workspace.mount(note)

## The original 523 랭킹 window (source_main_ranking_window over
## ai_users.state.exp_ranking). Without its original scenes it only says so.
func open_ranking() -> void:
	_open_window("ranking","랭킹","")
	if _open_original_feature("ranking"):return
	var note := UI.label("랭킹은 원본 523 UI 팩이 필요합니다.",14,UI.TEXT)
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	workspace.mount(note)

func open_schedule() -> void:
	_open_window("auto","자동사냥","")
	if not _open_original_feature("schedule"): open_macro_info()
	AUTO_SALE_QUESTION.window_opened(self)

func open_macro_info() -> void:
	_open_window("auto","자동사냥","사냥 상태 · 전투와 습득")
	var scroll := ScrollContainer.new()
	scroll.name = "AutoSettingsScroll"
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.add_theme_stylebox_override("panel",StyleBoxEmpty.new())
	workspace.mount(scroll)
	var col := VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(col)
	var player: Node = get_parent().get("player")
	var enabled := bool(player.get("auto_enabled")) if player != null else false
	var banner := PanelContainer.new()
	banner.name = "AutoStatusBanner"
	banner.add_theme_stylebox_override("panel",UI.chrome_panel(Color("151b1b"),UI.BRONZE,18))
	col.add_child(banner)
	var row := HBoxContainer.new()
	banner.add_child(row)
	var emblem := TextureRect.new()
	emblem.name = "SourceAutoActionIcon"
	_set_menu_source_action_art("auto",emblem)
	emblem.custom_minimum_size = Vector2(64,64)
	emblem.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	emblem.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	row.add_child(emblem)
	var status := UI.section("AUTO  ·  사냥 중" if enabled else "AUTO  ·  대기 중",22)
	status.name = "AutoStatusTitle"
	status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	status.autowrap_mode = TextServer.AUTOWRAP_OFF
	row.add_child(status)
	var toggle := UI.button("AUTO 끄기" if enabled else "AUTO 켜기",func() -> void:
		if workspace.was_scroll_dragged(scroll): return
		auto_pressed.emit()
		open_macro_info(),Vector2(220,48))
	toggle.name = "AutoSettingToggle"
	col.add_child(toggle)
	workspace.register_scroll_drag(scroll,toggle)
	var destinations = _window_script("res://scripts/ui/auto_hunting_destinations.gd").new()
	col.add_child(destinations)
	destinations.configure(get_parent())
	for pair: Array in [["목표 탐색","주변 몬스터 탐색 및 이동"],["전투","현재 장비와 스킬 · 등록된 자동 사용"],["습득","바닥 드랍을 통한 자동 아이템 습득"]]:
		col.add_child(HSeparator.new())
		col.add_child(UI.section(str(pair[0]),14))
		col.add_child(UI.section(str(pair[1]),12))
	var routes := HBoxContainer.new()
	col.add_child(routes)
	var maintenance_route := UI.button("자동 정비 · 대상/비용 확인",func() -> void:
		if not workspace.was_scroll_dragged(scroll): open_inventory_automation_settings("deposit"))
	maintenance_route.name = "AutoMaintenanceSettings"
	col.add_child(maintenance_route)
	workspace.register_scroll_drag(scroll,maintenance_route)
	for target: Array in [["skills","스킬 · 자동 사용"],["inventory","인벤토리"]]:
		var id: String = str(target[0])
		var route := UI.button(str(target[1]),func() -> void:
			if not workspace.was_scroll_dragged(scroll): _navigate(id))
		routes.add_child(route)
		workspace.register_scroll_drag(scroll,route)

func open_combat_log(system: bool = false) -> void:
	_open_window("log","전투 기록","오프라인 시스템 · 최근 120건")
	if _open_original_feature("combat_log",[system]): return
	var col: VBoxContainer = workspace.column()
	col.add_child(UI.label("전투 / 시스템 로그",21,UI.GOLD))
	var history := UI.rich("")
	history.fit_content = false
	history.scroll_active = true
	history.size_flags_vertical = Control.SIZE_EXPAND_FILL
	history.name = "CombatLogHistory"
	history.text = "\n".join(log_history) if not log_history.is_empty() else "아직 기록이 없습니다."
	col.add_child(history)
	combat_log_view = history

func toggle_inventory() -> void:
	if original_inventory_is_open():
		# The bag stays open under other windows: its button first brings it
		# back on top (a workspace window over it closes; an original window
		# opened after it goes below it). Only a bag already on top closes.
		if workspace != null and workspace.visible and active_section != "inventory":
			_close_workspace()
			return
		if original_main_ui_controller.has_method("raise_inventory") and original_main_ui_controller.raise_inventory():
			if pointer_transfer != null: pointer_transfer.cancel()
			return
		original_main_ui_controller.close_inventory()
		_close_workspace()
		return
	if active_section=="inventory" and workspace.visible:
		_close_workspace()
		return
	var started: int=FRAME_HITCH.now()
	_open_window("inventory","가방","")
	workspace.mount(lineage_inventory_ui)
	lineage_inventory_ui.prepare_native_inventory()
	lineage_inventory_ui.show()
	var problem: Dictionary = original_main_ui_bind_problem
	if is_instance_valid(original_main_ui_controller):
		var native: Dictionary=original_main_ui_controller.try_open_inventory()
		original_main_ui_status["inventory"]=native
		if native.get("handled",false):
			if pointer_transfer!=null:pointer_transfer.cancel()
			workspace.hide()
			lineage_inventory_ui.acknowledge_new_items()
			FRAME_HITCH.detail("ui.inventory_open.native",started)
			return
		problem=native
	if requires_original_inventory_ui():
		_close_workspace()
		_report_inventory_ui_unavailable(problem)
		return
	_report_original_fallback("가방",problem)
	lineage_inventory_ui.show_inventory()
	lineage_inventory_ui.acknowledge_new_items()
	FRAME_HITCH.detail("ui.inventory_open.fallback",started)

func open_character() -> void:
	_open_window("character","캐릭터 정보","")
	# When the selected original page handles the open, it owns the controls.
	# Avoid painting fallback equipment and resolving its artwork behind it.
	if lineage_side_ui.stats_page.visible:
		_on_original_character_page_requested("stats")
		if not workspace.visible:return
	elif is_instance_valid(original_main_ui_controller) and original_main_ui_controller.has_method("try_open_character_equipment"):
		var native: Dictionary=original_main_ui_controller.try_open_character_equipment()
		original_main_ui_status["character_equipment"]=native
		if native.get("handled",false):
			if pointer_transfer!=null:pointer_transfer.cancel()
			workspace.hide()
			_sync_screen_focus()
			return
	# With the original UI selected the TWILIGHT character window never
	# stands in for CharacterInfo_All (user report 2026-11-29: it appeared
	# "종종" — whenever unspent stat points refused the original stats page).
	var refused: Dictionary=original_main_ui_status.get("character_stats" if lineage_side_ui.stats_page.visible else "character_equipment",{})
	if _hold_original_inventory_window("캐릭터 정보",refused if refused is Dictionary else {}):return
	_mount_fallback_character()

## The original stat investment page (source_main_stat_window.gd), opened by
## CharacterInfo_StatInfo's 능력치 엘릭서 button. An older UI add-on without
## Elixir_List_Stat keeps the TWILIGHT stats tab (its + buttons) so unspent
## points stay spendable, and the player is told to update the add-on.
## `elixir`: the held 엘릭서 to spend there (consumable_service.open_owned_elixir).
func open_stat_distribution(elixir: Dictionary={}) -> void:
	_open_window("stat_points","스탯","")
	if _open_original_feature("stat_points",[] if elixir.is_empty() else [elixir]):return
	if _hold_original_inventory_window("스탯",original_main_ui_status.get("stat_points_window",{})):return
	_report_original_fallback("스탯",original_main_ui_status.get("stat_points_window",{}))
	lineage_side_ui._show_stats_page()
	_mount_fallback_character()

func _mount_fallback_character() -> void:
	var panel: PanelContainer = lineage_side_ui.character_panel
	panel.custom_minimum_size = Vector2.ZERO
	workspace.mount(panel)
	panel.show()
	lineage_side_ui.bind_item_art(self)
	lineage_side_ui.show_character(character_state)
	lineage_side_ui.mount_window_header(workspace)

func _on_original_character_page_requested(page: String) -> void:
	if not is_instance_valid(original_main_ui_controller):return
	if page!="stats":
		original_main_ui_controller.close_character()
		return
	# The existing tab handler has already selected stats. No source page is
	# picked from a class ID, alphabetical equipment member or default mode.
	if active_section!="character" or not workspace.visible:return
	var native: Dictionary=original_main_ui_controller.try_open_character_stats()
	original_main_ui_status["character_stats"]=native
	if native.get("handled",false):
		if pointer_transfer!=null:pointer_transfer.cancel()
		workspace.hide()
		_sync_screen_focus()

func open_detailed_status() -> void:
	# The original 523 CharacterInfo_StatInfo_Detail over the same values.
	if is_instance_valid(original_main_ui_controller) and original_main_ui_controller.has_method("try_open_stat_detail_window"):
		var native: Dictionary = original_main_ui_controller.try_open_stat_detail_window()
		original_main_ui_status["stat_detail_window"] = native
		if native.get("handled",false):
			if pointer_transfer != null: pointer_transfer.cancel()
			if is_instance_valid(detail_window): detail_window.hide()
			return
		if _hold_original_inventory_window("상세 능력치",native):return
		_report_original_fallback("상세 능력치",native)
	if not is_instance_valid(detail_window):
		detail_window = RenewalWindowScript.new()
		$Root.add_child(detail_window)
		detail_window.bind_source_chrome(_source_chrome,_source_chrome_theme)
		detail_window.z_index = 220
		detail_window.closed.connect(func() -> void: detail_window.hide())
	detail_window.clear()
	detail_window.open("detailed_status","상세 스테이터스","")
	status_view = preload("res://scripts/ui/renewal_status.gd").new()
	detail_window.mount(status_view)
	status_view.configure(character_state)

func toggle_menu() -> void:
	if active_section=="menu" and workspace.visible:
		_close_workspace()
		return
	if is_instance_valid(original_main_ui_controller) and original_main_ui_controller.has_method("warm_full_menu_pages"):
		original_main_ui_controller.warm_full_menu_pages()
	_open_window("menu","전체 메뉴","")
	var controller_id: int=original_main_ui_controller.get_instance_id() if is_instance_valid(original_main_ui_controller) else 0
	if controller_id!=_menu_shell_controller_id:
		var outdated: Node2D=menu_original_shell.get("scene")
		if is_instance_valid(outdated):outdated.queue_free()
		menu_original_shell={}
		_menu_shell_controller_id=controller_id
		if is_instance_valid(menu_page):menu_page.queue_free();menu_page=null
		if controller_id!=0:
			menu_original_shell=original_main_ui_controller.full_menu_shell(_close_workspace)
			original_main_ui_status["full_menu"]=_inventory_status_summary(menu_original_shell)
	# Build the menu tiles once and re-mount them; _park_shared_panels moves the
	# page out of the workspace before it is cleared, so it is never freed.
	if not is_instance_valid(menu_page): _build_menu_page()
	workspace.mount(menu_page)
	var shell: Node2D=menu_original_shell.get("scene")
	var native: bool=is_instance_valid(shell)
	menu_category_filter.visible=not native
	menu_scroll_view.vertical_scroll_mode=ScrollContainer.SCROLL_MODE_SHOW_NEVER if native else ScrollContainer.SCROLL_MODE_AUTO
	if native:
		workspace.use_original_menu_frame(menu_original_shell.source_rect,menu_original_shell.coordinates)
		if shell.get_parent()==null:workspace.content.add_child(shell)
		else:shell.reparent(workspace.content,false)
		shell.show()
		var list: Rect2=menu_original_shell.list_rect
		menu_page.set_anchors_preset(Control.PRESET_TOP_LEFT)
		menu_page.position=list.position
		menu_page.size=list.size
		original_main_ui_controller.sync_full_menu_header(true)
	menu_page.show()
	# Opening the menu rescans once (a user action, not a frame); later HUD
	# refreshes while it stays open reuse the runtime's cached answer.
	refresh_collection_menu_notice(true)
	# A freshly opened menu always starts on "전체" at the top, as before.
	_select_menu_category(0)

func _select_menu_category(index: int) -> void:
	var names: Array[String] = MENU_CATEGORY_NAMES
	menu_category_index = clampi(index,0,names.size()-1)
	for position: int in menu_category_buttons.size():
		menu_category_buttons[position].set_pressed_no_signal(position == menu_category_index)
	var category: String = names[menu_category_index]
	for tile: Control in menu_tiles: tile.visible = category == "전체" or tile.get_meta("menu_category") == category
	for space: Control in menu_original_spaces:space.visible=category=="전체" and menu_original_shell.get("ok",false)
	if is_instance_valid(menu_extra_heading):menu_extra_heading.visible=category=="전체"
	for group_label: Label in menu_extra_group_labels:
		if is_instance_valid(group_label):group_label.visible=category=="전체"
	if is_instance_valid(menu_scroll_view): menu_scroll_view.scroll_vertical = 0

const MENU_CATEGORY_NAMES: Array[String] = ["전체","캐릭터·성장","사냥·모험","상점·생활"]

## The original 523 전체 메뉴 grid (Hud_TopMenu ListView 350x470 of 70x67
## MainMenu_* panels with no item margin; MainMenuUIButtons FixedColumn 1-5,
## FixedRow 1-7): five columns, seven rows on screen, the rest by scrolling.
const MENU_GRID_COLUMNS: int = 5
const MENU_TILE_SIZE: Vector2 = Vector2(70,67)
const MENU_VISIBLE_ROWS: int = 7

## Pinned original 523 MainMenuUIButtons.FixedRow/FixedColumn, joined by
## AssetView.FilePath, flattened to 7×5. Empty is a reserved original cell
## without an equivalent active owner here. The schedule tile routes to
## Schedule_All, whose Options tab still opens the auto-combat options.
const ORIGINAL_MENU_CELLS: Array[String] = [
	"crafting","exchange","변신","마법인형","성물",
	"source_dungeons","attendance","pass","skill_card523","equipment_collections",
	"clan523","","memory_places","ranking","",
	"pvp_book","refine523","post","guardians","emblems",
	"half_elixir","auto","weapon_mastery","","domination_stone",
	"titles","","siege523","settings","restart",
	"monsterbook523","","","","",
]

## The TWILIGHT-only tiles below the original block, in groups (user
## 523.1260 "줄세개 매뉴 정렬 필요"). The client has no cell for them, so they
## follow the original block's own reading order: movement/hunting first
## (월드맵 leads, as before), then the character and its growth, then
## shops, storage and system. Each group starts on its own row under its
## name; the group is also the tile's category filter in the pack-free menu.
const MENU_EXTRA_GROUPS: Array = [
	["사냥·모험",["map","quests","status_board","content523","field_activities523","expedition","log","아이템","ai_users","clan_manage523"]],
	["캐릭터·성장",["character","inventory","skills","enhance","forge523","combinations","card_swap523","quick_change523","quick_summon523","death523"]],
	["상점·생활",["shop","warehouse","bless_refine523","promo_code","class_select","save","save_export"]],
]

## TWILIGHT-only tiles whose screen the original HUD already opens (user
## decision 2026-12-10: "원본 HUD 버튼과 기능이 겹치는 것은 정리"): Hud_TopMenu
## 가방 / 스킬 / 상점 / 퀘스트, the character portrait and the minimap's world
## map. They leave the original full menu; the pack-free menu keeps them.
const HUD_DUPLICATE_TILES: Array[String]=["inventory","skills","shop","quests","character","map"]

## TWILIGHT-only tiles whose screen another original route already opens
## (user decision 2026-12-22: keep only the extra tiles whose destination the
## original menu or another original screen cannot reach). Each route was
## checked by real taps on Main with the UI pack: 카드 교체 (the HUD's 카드
## 교체 button), 전투 기록 (the HUD chat button), 인형 탐험 (마법인형 > 탐험),
## 용해·질서의 연금 (연금술 > 질서), 쿠폰 코드 (설정 > 정보), 장비 강화
## (가방 > 아이템 > 강화). They leave the original full menu; the pack-free
## menu keeps them, and their sections still open from those routes.
const ORIGINAL_ROUTE_TILES: Array[String]=["card_swap523","log","expedition","bless_refine523","promo_code","enhance"]

## Category of a menu section (the pack-free filter, and the extra groups).
static func menu_category_of(section_id: String) -> String:
	for group: Array in MENU_EXTRA_GROUPS:
		if section_id in group[1]:return str(group[0])
	if section_id in ["character","class_select","변신","마법인형","성물","equipment_collections","emblems","clan523","clan_emblem523","guardians","growth96","combinations","half_elixir","domination_stone","titles","totems","skill_card523","card_swap523","quick_change523","quick_summon523"]:return "캐릭터·성장"
	if section_id in ["inventory","skills","map","memory_places","monsterbook523","quests","status_board","source_dungeons","content523","field_activities523","auto","enhance","아이템","siege523"]:return "사냥·모험"
	return "상점·생활"

## Index of a TWILIGHT-only tile's group (MENU_EXTRA_GROUPS; unknown last).
static func menu_extra_group(section_id: String) -> int:
	for index: int in MENU_EXTRA_GROUPS.size():
		if section_id in MENU_EXTRA_GROUPS[index][1]:return index
	return MENU_EXTRA_GROUPS.size()-1

## Preserve source cell indices even for unavailable/paused owners. Only
## available local tiles go after the entire seven-row original block,
## ordered by MENU_EXTRA_GROUPS (group, then the group's own order).
static func place_menu_pairs(pairs: Array) -> Array:
	var by_section: Dictionary = {}
	for pair: Array in pairs:by_section[str(pair[0])]=pair
	var result: Array = []
	for id: String in ORIGINAL_MENU_CELLS:result.append(by_section.get(id,[]))
	var extras: Array = []
	for pair: Array in pairs:
		if not str(pair[0]) in ORIGINAL_MENU_CELLS:extras.append(pair)
	var rank: Callable = func(pair: Array) -> int:
		var id: String = str(pair[0])
		var group: int = menu_extra_group(id)
		var within: int = (MENU_EXTRA_GROUPS[group][1] as Array).find(id) if group < MENU_EXTRA_GROUPS.size() else -1
		return group*1000+(within if within >= 0 else 999)
	var stable: Array = []
	for index: int in extras.size():stable.append([rank.call(extras[index]),index,extras[index]])
	stable.sort()
	for entry: Array in stable:result.append(entry[2])
	return result

static func _new_menu_grid(name_value: String) -> GridContainer:
	var grid:=GridContainer.new()
	grid.name=name_value
	grid.columns=MENU_GRID_COLUMNS
	grid.mouse_filter=Control.MOUSE_FILTER_PASS
	grid.add_theme_constant_override("h_separation",0)
	grid.add_theme_constant_override("v_separation",0)
	return grid

func _build_menu_page() -> void:
	var col := VBoxContainer.new()
	col.name = "MenuPage"
	menu_page = col
	var categories:=HBoxContainer.new()
	menu_category_filter = categories
	categories.name="MenuCategoryFilter"
	categories.custom_minimum_size.y=32
	categories.add_theme_constant_override("separation",4)
	col.add_child(categories)
	var category_group:=ButtonGroup.new()
	menu_category_buttons = []
	for index: int in MENU_CATEGORY_NAMES.size():
		var category_button: Button = UI.button(MENU_CATEGORY_NAMES[index],func() -> void: _select_menu_category(index),Vector2(0,32))
		category_button.name = "MenuCategory_%d" % index
		category_button.toggle_mode = true
		category_button.button_group = category_group
		category_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		category_button.add_theme_font_size_override("font_size",13)
		category_button.add_theme_stylebox_override("pressed",UI.slot_frame(UI.GOLD,true))
		categories.add_child(category_button)
		menu_category_buttons.append(category_button)
	var menu_scroll:=ScrollContainer.new()
	menu_scroll_view = menu_scroll
	menu_scroll.name="MenuContentScroll"
	menu_scroll.size_flags_vertical=Control.SIZE_EXPAND_FILL
	menu_scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	menu_scroll.vertical_scroll_mode=ScrollContainer.SCROLL_MODE_AUTO
	menu_scroll.scroll_deadzone=8
	# No panel inset: the 470-high original list shows exactly seven 67 rows.
	var transparent := StyleBoxEmpty.new()
	menu_scroll.add_theme_stylebox_override("panel",transparent)
	menu_scroll.add_theme_stylebox_override("focus",transparent)
	col.add_child(menu_scroll)
	# 원본 그리드: Hud_TopMenu ListView 350x470, MainMenu_* Panel 70x67, item
	# margin 0, MainMenuUIButtons FixedColumn 1-5 / FixedRow 1-7 (5열, 7행 표시).
	var grid:=_new_menu_grid("MenuGrid")
	var grid_center:=CenterContainer.new()
	grid_center.name="MenuGridCenter"
	grid_center.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	grid_center.mouse_filter = Control.MOUSE_FILTER_PASS
	menu_scroll.add_child(grid_center)
	var native: bool=menu_original_shell.get("ok",false)
	var extra_grid: GridContainer=grid
	var extra_grids: Array[GridContainer] = []
	var sections: VBoxContainer = null
	menu_extra_heading=null
	menu_extra_group_labels=[]
	if native:
		# Reserved cells have no button, but a finger can start scrolling there.
		workspace.register_scroll_drag(menu_scroll,grid_center)
		sections=VBoxContainer.new()
		sections.mouse_filter=Control.MOUSE_FILTER_PASS
		sections.add_theme_constant_override("separation",6)
		grid_center.add_child(sections)
		sections.add_child(grid)
		menu_extra_heading=UI.label("추가 기능",12,UI.GOLD)
		menu_extra_heading.name="MenuExtraHeading"
		menu_extra_heading.mouse_filter=Control.MOUSE_FILTER_IGNORE
		sections.add_child(menu_extra_heading)
		# One labelled grid per group, each starting on its own row.
		for group_index: int in MENU_EXTRA_GROUPS.size():
			var group:=VBoxContainer.new()
			group.name="MenuExtraGroup_%d" % group_index
			group.mouse_filter=Control.MOUSE_FILTER_PASS
			group.add_theme_constant_override("separation",2)
			var group_label: Label=UI.label(str(MENU_EXTRA_GROUPS[group_index][0]),11,UI.TEXT)
			group_label.name="MenuExtraGroupLabel"
			group_label.mouse_filter=Control.MOUSE_FILTER_IGNORE
			group.add_child(group_label)
			menu_extra_group_labels.append(group_label)
			var group_grid: GridContainer=_new_menu_grid("MenuExtraGrid")
			group.add_child(group_grid)
			sections.add_child(group)
			extra_grids.append(group_grid)
		extra_grid=extra_grids[0]
	else:
		grid_center.add_child(grid)
	var tiles: Array[Control] = []
	menu_tiles = tiles
	var menu_pairs: Array = [
		["crafting","제작"],["exchange","거래소"],["변신","변신"],["마법인형","마법인형"],["성물","성물"],
		["source_dungeons","던전"],["attendance","출석체크"],["post","우편함"],["pass","패스"],["pvp_book","PvP 도감"],["ranking","랭킹"],["skill_card523","스킬 카드"],["equipment_collections","장비 컬렉션"],
		["clan523","혈맹"],["memory_places","기억 장소"],["refine523","질서의 연금"],["guardians","수호성"],["emblems","문양"],
		["half_elixir","하프 엘릭서"],["auto","스케줄" if native else "자동사냥"],["weapon_mastery","무기 숙련"],
		["domination_stone","지배석"],["titles","작위"],["settings","설정"],["restart","재시작"],["monsterbook523","몬스터 도감"],["siege523","성 관리"],
		["map","월드맵"],["character","캐릭터·장비"],["inventory","인벤토리"],["skills","스킬"],["quests","퀘스트"],
		["아이템","아이템 도감"],["enhance","장비 강화"],["forge523","대장간"],["warehouse","창고"],["shop","잡화 상점"],
		["card_swap523","카드 다시 뽑기"],["quick_change523","빠른 변신"],["quick_summon523","빠른 소환"],["expedition","인형 탐험"],
		["status_board","현황판"],["combinations","조합"],["bless_refine523","용해·질서의 연금"],
		["content523","에스카로스"],["field_activities523","요정 숲·영지 활동"],["death523","사망 복구"],["log","전투 기록"],
		["promo_code","쿠폰 코드"],["class_select","클래스 선택"],["ai_users","AI 유저"],["clan_manage523","혈맹 관리"],["save","저장"],["save_export","세이브 내보내기"],
	]
	menu_pairs = menu_pairs.filter(func(pair: Array) -> bool:
		var id: String = str(pair[0])
		return not id in RETIRED_SECTIONS and (id!="monsterbook523" or MONSTERBOOK_RUNTIME.progression_enabled()) and not (native and (id in HUD_DUPLICATE_TILES or id in ORIGINAL_ROUTE_TILES)))
	menu_pairs = place_menu_pairs(menu_pairs)
	menu_original_spaces.clear()
	for index: int in menu_pairs.size():
		var pair: Array = menu_pairs[index]
		if pair.is_empty():
			var space := Control.new()
			space.name="OriginalMenuSpace_%d" % index
			space.custom_minimum_size=MENU_TILE_SIZE
			space.mouse_filter=Control.MOUSE_FILTER_IGNORE
			grid.add_child(space)
			menu_original_spaces.append(space)
			continue
		var section_id: String = str(pair[0])
		var button: Button = UI.button("",func() -> void:
			if not workspace.was_scroll_dragged(menu_scroll):
				_navigate(section_id),MENU_TILE_SIZE)
		if section_id in ["emblems","guardians","growth96","combinations","titles","totems","monsterbook523"]:
			button.set_script(preload("res://scripts/growth/growth_touch_button.gd"))
			button.scroll_host = workspace
			button.scroll_area = menu_scroll
		button.name = "MenuTile_"+section_id
		button.set_meta("menu_category", menu_category_of(section_id))
		var source_cell: bool = native and index < ORIGINAL_MENU_CELLS.size()
		# The authored main-menu panels are transparent between tiles.
		button.add_theme_stylebox_override("normal",transparent if source_cell else UI.slot_frame())
		button.add_theme_stylebox_override("hover",UI.slot_frame(UI.GOLD,true))
		button.add_theme_stylebox_override("pressed",UI.slot_frame(UI.GOLD,true))
		var artwork := TextureRect.new()
		var source_schedule: bool = native and section_id == "auto"
		if source_schedule:
			artwork.name="SourceScheduleIcon"
			_set_menu_source_action_art("schedule",artwork)
		elif section_id in ["inventory","skills","quests","auto","shop"]:
			artwork.name="SourceActionIcon"
			_set_menu_source_action_art(section_id,artwork)
		else:
			artwork.texture = UI.icon("character" if section_id == "growth96" else ("log" if section_id == "death523" else ("map" if section_id == "source_dungeons" else ("quest" if section_id in ["quests","monsterbook523"] else ("inventory" if section_id in ["equipment_collections","totems"] else ("shop" if section_id == "promo_code" else ("save" if section_id == "save_export" else section_id)))))))
		artwork.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		artwork.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		artwork.position = Vector2(19,4)
		artwork.size = Vector2(32,32)
		if source_schedule and artwork.texture != null:
			# The atlas frame has transparent margins like the other source tiles.
			artwork.size = artwork.texture.get_size()
			artwork.position = (MENU_TILE_SIZE - artwork.size) * 0.5
		artwork.mouse_filter = Control.MOUSE_FILTER_IGNORE
		button.add_child(artwork)
		# A tile without a client MainMenu_* scene: picture on top, the caption
		# (at most two lines) below it inside the 70x67 cell.
		var caption:=UI.label(str(pair[1]),11,UI.TEXT)
		caption.anchor_right=1
		caption.offset_left=1;caption.offset_right=-1
		caption.offset_top=37;caption.offset_bottom=66
		if source_schedule and artwork.texture != null:
			caption.offset_top = 48
			caption.offset_bottom = 62
		caption.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
		caption.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
		caption.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		caption.add_theme_constant_override("line_spacing",-2)
		caption.mouse_filter = Control.MOUSE_FILTER_IGNORE
		button.add_child(caption)
		if section_id == "domination_stone": _mount_domination_menu_tile(button,artwork,caption)
		else: _mount_original_menu_tile(section_id,button,artwork,caption)
		# A caption-only tile (no picture) centres its caption in the cell
		# instead of hanging under an empty picture area.
		if caption.visible and artwork.texture == null and not artwork.name in ["SourceActionIcon","SourceScheduleIcon"]:
			caption.offset_top = 2
			caption.offset_bottom = MENU_TILE_SIZE.y - 2
		var tile_grid: GridContainer=grid
		if index>=ORIGINAL_MENU_CELLS.size():
			tile_grid=extra_grids[mini(menu_extra_group(section_id),extra_grids.size()-1)] if not extra_grids.is_empty() else extra_grid
		tile_grid.add_child(button)
		tiles.append(button)
		workspace.register_scroll_drag(menu_scroll,button)

func _set_menu_source_action_art(section: String, art: TextureRect) -> void:
	var routed:Dictionary={}
	if is_instance_valid(original_main_ui_controller) and original_main_ui_controller.has_method("menu_action_art"):
		routed=original_main_ui_controller.menu_action_art(section)
	art.texture=routed.get("texture")
	art.material=routed.get("material")
	# Without the original, the existing button caption remains usable.

func _refresh_menu_action_art() -> void:
	if is_instance_valid(workspace):
		var emblem:=workspace.find_child("SourceAutoActionIcon",true,false) as TextureRect
		if emblem!=null:_set_menu_source_action_art("auto",emblem)
	if not is_instance_valid(menu_page):return
	for tile:Control in menu_tiles:
		if not is_instance_valid(tile):continue
		var art:=tile.get_node_or_null("SourceActionIcon") as TextureRect
		if art!=null:_set_menu_source_action_art(str(tile.name).trim_prefix("MenuTile_"),art)

## The original MainMenu_DominationStone tile replaces the tile picture and
## caption when the original UI pack is bound (no picture otherwise).
func _mount_domination_menu_tile(button: Button, artwork: TextureRect, caption: Label) -> void:
	artwork.texture = null
	if not is_instance_valid(original_main_ui_controller) or not original_main_ui_controller.has_method("domination_menu_tile"): return
	var tile: Dictionary = original_main_ui_controller.domination_menu_tile()
	if not tile.get("ok",false): return
	var scene: Node2D = tile.scene
	# MainMenu_DominationStone's 70x67 panel is anchored at its centre.
	scene.position = MENU_TILE_SIZE*0.5
	button.add_child(scene)
	# Its existing outer tile is the only owner of taps and swipe cancellation.
	preload("res://scripts/ui/original_ui/source_main_menu_tiles.gd")._ignore_input(scene)
	preload("res://scripts/ui/original_ui/source_main_menu_tiles.gd").bind_feedback(button,scene)
	caption.hide()

## The client's MainMenu_* tile (picture and caption) of a menu section that
## has one; the TWILIGHT button keeps the tap and the scroll drag. Without the
## pack (or for sections the client has no tile for) the tile is unchanged.
func _mount_original_menu_tile(section_id: String, button: Button, artwork: TextureRect, caption: Label) -> void:
	if not is_instance_valid(original_main_ui_controller) or not original_main_ui_controller.has_method("menu_tile"): return
	var tile: Dictionary = original_main_ui_controller.menu_tile(section_id)
	original_main_ui_status["menu_tile_"+section_id] = {"ok":tile.get("ok",false),"code":str(tile.get("code","")),"member":str(tile.get("member",""))}
	if not tile.get("ok",false): return
	var scene: Node2D = tile.scene
	# MainMenu_*'s 70x67 panel is anchored at its centre.
	scene.position = MENU_TILE_SIZE*0.5
	button.add_child(scene)
	preload("res://scripts/ui/original_ui/source_main_menu_tiles.gd")._ignore_input(scene)
	preload("res://scripts/ui/original_ui/source_main_menu_tiles.gd").bind_feedback(button,scene)
	artwork.texture = null
	artwork.hide()
	caption.hide()
	if tile.get("notice") is Node2D:button.set_meta("source_notice",tile.notice)

## 장비 컬렉션 menu tile red dot (컬렉션 등록 가능): on while world.item_book523
## (아이템 컬렉션 and its 96레벨 증표 rows) has a registrable collection. The
## answer is the runtime's cached summary (rescanned only on a bag or
## registration change, or `rescan`), so a HUD refresh costs a key compare.
## The original MainMenu_Collection tile shows its own authored Panel/Sp_New
## (Hud_IconNew); without that tile a small TWILIGHT dot sits in the corner.
const COLLECTION_NOTICE_SECTION: String = "equipment_collections"
var collection_menu_notice: bool = false

func refresh_collection_menu_notice(rescan: bool = false) -> bool:
	var owner: Node = get_parent()
	var book: Variant = owner.get("item_book523") if owner != null else null
	if rescan and book is Object and book.has_method("mark_registrable_dirty"): book.mark_registrable_dirty()
	collection_menu_notice = book is Object and book.has_method("any_registrable") and bool(book.any_registrable())
	var tile: Control = null
	for candidate: Control in menu_tiles:
		if is_instance_valid(candidate) and candidate.name == "MenuTile_"+COLLECTION_NOTICE_SECTION: tile = candidate
	if tile == null: return collection_menu_notice
	var source_dot: Variant = tile.get_meta("source_notice") if tile.has_meta("source_notice") else null
	var fallback: Control = tile.get_node_or_null("CollectionNotice") as Control
	if source_dot is Node2D and is_instance_valid(source_dot):
		(source_dot as Node2D).visible = collection_menu_notice
		if fallback != null: fallback.hide()
		return collection_menu_notice
	if fallback == null:
		if not collection_menu_notice: return false
		fallback = Panel.new()
		fallback.name = "CollectionNotice"
		var dot := StyleBoxFlat.new()
		dot.bg_color = Color(0.86, 0.12, 0.1)
		dot.set_corner_radius_all(6)
		fallback.add_theme_stylebox_override("panel", dot)
		fallback.size = Vector2(12, 12)
		fallback.position = Vector2(MENU_TILE_SIZE.x - 15, 3)
		fallback.mouse_filter = Control.MOUSE_FILTER_IGNORE
		tile.add_child(fallback)
	fallback.visible = collection_menu_notice
	return collection_menu_notice

## The original 523 콘텐츠 현황판 (StatusBoard_All, world.routines).
func open_status_board() -> void:
	_open_window("status_board","현황판","")
	var native: Dictionary = {"ok":false,"code":"source_status_board_controller_unavailable"}
	if is_instance_valid(original_main_ui_controller) and original_main_ui_controller.has_method("try_open_status_board"):
		native = original_main_ui_controller.try_open_status_board(get_parent())
	original_main_ui_status["status_board"] = native
	if native.get("handled",false):
		if pointer_transfer != null: pointer_transfer.cancel()
		workspace.hide()
		_sync_screen_focus()
		return
	var note := UI.label(preload("res://scripts/ui/source523_item_identity.gd").screen_text("현황판은 원본 523 UI 팩(StatusBoard_All)이 필요합니다.\n"+str(native.get("code",native.get("error","")))),14,UI.TEXT)
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	workspace.mount(note)

## The local 523 혈맹 (world.clan523): creation, level, donation, weekly
## reward, level buffs. The original Clan_All window CSBs are not in the 523
## UI add-on (only the emblem popup is), so this panel uses plain controls.
## TWILIGHT AI 유저 · PvP · 적대 (scripts/ai_users, docs/ai_users.md).
## 성 관리 (켄트 성 공성전): the original 523 siege window (source_main_siege_window).
## Without its scenes the same siege is in the AI user window.
func open_siege523() -> void:
	_open_window("siege523","성 관리","")
	if not _open_original_feature("siege"): open_ai_users()

## 성 관리 (castle_panel.gd): what a castle gives its holder.
func open_kent_castle523(castle: int = 3) -> void:
	_open_window("kent_castle523",{3:"켄트 성",54:"기란 성",68:"아덴 성"}[castle],"성주 혜택")
	var scroll := ScrollContainer.new()
	scroll.name = "KentCastleScroll"
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	workspace.mount(scroll)
	var view := preload("res://scripts/siege523/castle_panel.gd").new()
	view.castle = castle
	scroll.add_child(view)
	view.configure(self, scroll)

func open_ai_users() -> void:
	_open_window("ai_users","AI 유저","성향 · PvP · 적대 혈맹")
	var scroll := ScrollContainer.new()
	scroll.name = "AiUsersScroll"
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	workspace.mount(scroll)
	var view := preload("res://scripts/ai_users/ai_user_panel.gd").new()
	scroll.add_child(view)
	view.configure(self, scroll)

## 혈맹원 · 가입 신청 · 직위 · 적대 · 동맹 · 혈맹 레이드 (clan523_society /
## clan523_raid). The original Clan_Tab_Join_Member/Request/Rank CSBs are not
## connected, so this window uses plain controls like the AI user window.
func open_clan_manage523(section: String = "all") -> void:
	_open_window("clan_manage523","혈맹 관리","혈맹원 · 가입 신청 · 외교 · 혈맹 레이드")
	var scroll := ScrollContainer.new()
	scroll.name = "ClanManageScroll"
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	workspace.mount(scroll)
	var view := preload("res://scripts/clan523/clan523_manage_panel.gd").new()
	scroll.add_child(view)
	view.configure(self, scroll, section)

## The original 혈맹 레이드 popup (source_main_clan_raid_window); without its
## records the 레이드 list of 혈맹 관리.
func open_clan_raid523() -> void:
	if get_parent().clan523.has_clan():
		_open_window("clan_raid523","혈맹 레이드","")
		if _open_original_feature("clan_raid"):return
	open_clan_manage523("raids")

## 혈맹 출석: the original attends when a member opens the clan (the window has
## no button for it, only the notice "혈맹 출석을 완료했습니다."); once a game day.
func _attend_clan523() -> void:
	var runtime: Variant = get_parent().get("clan523") if get_parent() != null else null
	if not runtime is Object or not runtime.has_method("attend") or not runtime.attendance_quote().get("ok",false): return
	var result: Dictionary = runtime.attend(get_parent())
	show_message(str(result.get("reason","")))
	if result.get("ok",false): append_log(str(result.reason))

func open_clan523() -> void:
	_attend_clan523()
	_open_window("clan523","혈맹","혈맹 정보 · 기부 · 혈맹 관리")
	if is_instance_valid(original_main_ui_controller) and original_main_ui_controller.has_method("try_open_clan_window"):
		var native: Dictionary = original_main_ui_controller.try_open_clan_window(get_parent())
		original_main_ui_status["clan_window"] = native
		if native.get("handled",false):
			if pointer_transfer != null: pointer_transfer.cancel()
			workspace.hide()
			_sync_screen_focus()
			return
		if _hold_original_inventory_window("혈맹",native):return
		_report_original_fallback("혈맹",native)
	var scroll := ScrollContainer.new()
	scroll.name = "Clan523Scroll"
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	workspace.mount(scroll)
	var view := preload("res://scripts/clan523/clan523_panel.gd").new()
	scroll.add_child(view)
	view.configure(self, scroll)

## Original dungeon list restricted to the exact Escaros entry from the
## Escaros menu tile. Remaining local field activities have their own route.
func open_escaros523() -> void:
	_open_source_dungeons("world",314,"content523","에스카로스")

func open_content523() -> void:
	_open_window("field_activities523","요정 숲·영지 활동","")
	var scroll := ScrollContainer.new()
	scroll.name = "Content523Scroll"
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	workspace.mount(scroll)
	var view := preload("res://scripts/content523/content523_panel.gd").new()
	scroll.add_child(view)
	view.configure(self, scroll)

## The original 요정 숲 방어전 page over 요정 숲·영지 활동 (`page`), which waits
## hidden and comes back with the page's Btn_Back and the back key.
func open_elf_defense523(page: Control) -> bool:
	return _open_original_feature("elf_defense",[page])

func return_to_content523() -> void:
	if active_section!="field_activities523" or not is_instance_valid(workspace):return
	workspace.show()
	_sync_screen_focus()
	var page: Node=workspace.find_child("Content523Panel",true,false)
	if page!=null:page.refresh()

## The original 523 혈맹 문장 선택 popup (Clan_Popup_Symbol, world.emblem523).
func open_clan_emblem523() -> void:
	_open_window("clan_emblem523","혈맹 문장","")
	var native: Dictionary = {"ok":false,"code":"source_emblem_window_controller_unavailable"}
	if is_instance_valid(original_main_ui_controller) and original_main_ui_controller.has_method("try_open_emblem_window"):
		native = original_main_ui_controller.try_open_emblem_window(get_parent())
	original_main_ui_status["emblem_window"] = native
	if native.get("handled",false):
		if pointer_transfer != null: pointer_transfer.cancel()
		workspace.hide()
		_sync_screen_focus()
		return
	var note := UI.label(preload("res://scripts/ui/source523_item_identity.gd").screen_text("혈맹 문장은 원본 523 UI 팩(Clan_Popup_Symbol)과 원본 정의 ZIP이 필요합니다.\n"+str(native.get("problem",native.get("code","")))),14,UI.TEXT)
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	workspace.mount(note)

## The original 523 재료 아이템 출처 popup over the current screen.
func open_item_acquisition523(item_class_id: int, item_name: String = "", blessing_recipe: String = "", recipe_links: Array[Dictionary] = []) -> Dictionary:
	var native: Dictionary = {"ok":false,"code":"source_acquisition_popup_controller_unavailable"}
	if is_instance_valid(original_main_ui_controller) and original_main_ui_controller.has_method("try_open_acquisition"):
		native = original_main_ui_controller.try_open_acquisition(get_parent(),item_class_id,item_name,blessing_recipe,recipe_links)
	original_main_ui_status["acquisition_popup"] = native
	return native

func open_bag_item_collection(item_class_id: int, uid: String, register: bool=false) -> Dictionary:
	if not is_instance_valid(original_main_ui_controller): return {"ok":false,"handled":false}
	var native: Dictionary=original_main_ui_controller.try_open_overlay_window("item_book",[item_class_id,uid,register])
	original_main_ui_status["item_book_window"]=_inventory_status_summary(native)
	if native.get("handled",false):
		if pointer_transfer != null: pointer_transfer.cancel()
		workspace.hide()
		active_section="item_book"
		_sync_screen_focus()
	else:
		show_message("현재 등록할 수 있는 컬렉션이 없습니다." if native.get("code")=="source_item_book_has_no_registration" else "이 아이템의 원본 컬렉션을 열 수 없습니다.")
	return native

## Opens the original 523 feature window `key` (source_main_hud
## try_open_feature_window) over the workspace; false keeps the TWILIGHT view.
func _open_original_feature(key: String, args: Array=[]) -> bool:
	if not is_instance_valid(original_main_ui_controller) or not original_main_ui_controller.has_method("try_open_feature_window"):return false
	var native: Dictionary=original_main_ui_controller.try_open_feature_window(key,args)
	original_main_ui_status[key+"_window"]=native
	if not native.get("handled",false):return false
	if pointer_transfer != null: pointer_transfer.cancel()
	workspace.hide()
	_sync_screen_focus()
	return true

## 상점's 클래스 성별 변경 (gender_change523.gd): its original window, else the
## original question alone (each class has at most one other sex).
func open_gender_change() -> bool:
	var change: Script=preload("res://scripts/characters/gender_change523.gd")
	var world: Node=get_parent()
	var refusal: String=change.refusal(world)
	if not refusal.is_empty():
		show_message(refusal)
		return false
	if is_instance_valid(original_main_ui_controller) and original_main_ui_controller.feature_window_available("gender_change"):
		_open_window("gender_change","클래스 성별 변경","")
		if _open_original_feature("gender_change"):return true
		_close_workspace()
		return false
	var target: int=change.other(world)
	return confirm_source_action("클래스 성별 변경",change.sentence(str(world.job_class),target)+"\n"+change.question(),"구매",func(_count: int=1) -> void:
		load("res://scripts/ui/original_ui/source_main_gender_window.gd").pay(world,target))!=null

## The original 523 domination stone window (source_main_domination_stone_window).
func open_domination_stone() -> void:
	_open_window("domination_stone","지배석","")
	var native: Dictionary = {"ok":false,"code":"source_domination_window_controller_unavailable"}
	if is_instance_valid(original_main_ui_controller) and original_main_ui_controller.has_method("try_open_domination_window"):
		native = original_main_ui_controller.try_open_domination_window(get_parent())
	original_main_ui_status["domination_window"] = native
	if native.get("handled",false):
		if pointer_transfer != null: pointer_transfer.cancel()
		workspace.hide()
		_sync_screen_focus()
		return
	var note := UI.label(preload("res://scripts/ui/source523_item_identity.gd").screen_text("지배석 창은 원본 523 UI 팩(DominationStoneScene)이 필요합니다.\n"+str(native.get("code",native.get("error","")))),14,UI.TEXT)
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	workspace.mount(note)

func _open_utility_panel(title: String) -> void:
	var section := "utility"
	if title.contains("상점"): section="shop"
	elif title.contains("스킬"): section="skills"
	elif title.contains("강화"): section="enhance"
	elif title.contains("설정"): section="settings"
	elif title.contains("자동사냥"): section="auto"
	_open_window(section,title,"TWILIGHT · 현재 게임 데이터와 연결된 기능")
	workspace.mount(utility_panel)
	utility_panel.show()
	utility_panel.add_theme_stylebox_override("panel",UI.box(Color("11171d"),UI.BRONZE,10))
	_clear_children(utility_body)
	utility_title.hide()
	utility_scroll.custom_minimum_size = Vector2.ZERO
	var box: VBoxContainer = utility_panel.get_child(0)
	(box.get_child(box.get_child_count()-1) as Control).hide()

func open_card_fusion(category: String) -> void:
	if not CARD_RULES.CATEGORIES.has(category): return
	card_fusion_return_category = category
	_open_window("card_fusion", category + " 카드 합성", "")
	if _open_original_feature("card_fusion",[category]):return
	var view: Control = CardFusionView.new()
	card_fusion_view = view
	workspace.mount(view)
	view.source_point_progress=Callable(self,"source_fusion_progress")
	view.configure(catalog_data, card_collection_state, category)
	view.fuse_requested.connect(_confirm_card_fusion_request)
	view.point_reward_requested.connect(_claim_source_fusion_reward)

func open_catalog(category: String) -> void:
	var started: int = FRAME_HITCH.now()
	_open_catalog_impl(category)
	# Use a bounded ASCII vocabulary so the Android report keeps the category.
	var category_key: String = {"변신":"transform","마법인형":"doll","성물":"relic","아이템":"item"}.get(category,"other")
	var route: String = "browser" if catalog_browser_active else "native"
	FRAME_HITCH.detail("ui.catalog_open." + category_key + "." + route, started)

func _open_catalog_impl(category: String) -> void:
	_reset_catalog_drag()
	_open_window(category,category,"")
	catalog_category = category
	# The native window owns its selected card and scroll position. Preparing
	# the other browser first loads the same card pictures before hiding it.
	if category in ["변신","마법인형","성물"] and _open_original_change_window(category):
		return
	_open_catalog_browser(category)

func _open_catalog_browser(category: String) -> void:
	catalog_browser_active = true
	workspace.mount(catalog_panel)
	catalog_panel.show()
	catalog_category = category
	if equipment_collection_button != null:
		equipment_collection_button.disabled = false
		equipment_collection_button.text = "장비 컬렉션"
		equipment_collection_button.tooltip_text = "장비 등록 컬렉션 열기 · 각인 구분 없음"
	# Restore the saved filters before building any rows or loading any previews.
	var saved: Dictionary = catalog_view_state.get(category,{})
	catalog_grade_filter = str(saved.get("grade","전체"))
	item_grade_filter = catalog_grade_filter
	item_slot_filter = "all"
	_refresh_item_filter_controls()
	collection_slot_filter.visible = category=="아이템"
	catalog_quickslot_button.visible = category == "아이템"
	catalog_quickslot_button.disabled = true
	collection_slot_filter.select(0)
	catalog_search.set_text(str(saved.get("query","")))
	collection_status.text = "아이템 정보" if category=="아이템" else "현재 적용: "+str(character_state.get("equipped",{}).get(category,{}).get("name","없음"))
	for grade_name: String in catalog_grade_buttons:
		catalog_grade_buttons[grade_name].set_pressed_no_signal(grade_name == catalog_grade_filter)
	playtest_grant_button.visible = category == "아이템"
	playtest_grant_button.disabled = true
	if playtest_grant_bulk_button != null:
		playtest_grant_bulk_button.visible = category == "아이템"
		playtest_grant_bulk_button.disabled = true
	playtest_aden_button.visible = category == "아이템"
	for grant: Button in playtest_scroll_buttons:
		grant.visible = category == "아이템"
	catalog_clear_button.visible = category != "아이템"
	catalog_test_toggle.visible = category == "아이템" and catalog_grant_tools_visible()
	if is_instance_valid(card_fusion_tab):
		card_fusion_tab.visible = CARD_RULES.CATEGORIES.has(category)
		card_awakening_tab.visible = CARD_RULES.CATEGORIES.has(category)
	catalog_test_tools.hide()
	catalog_test_toggle.button_pressed = false
	_filter_catalog_results(catalog_search.text)
	catalog_page = clampi(int(saved.get("page",0)),0,_catalog_page_count()-1)
	_catalog_restore_id = str(saved.get("id",""))
	if not _catalog_restore_id.is_empty() and CARD_RULES.CATEGORIES.has(category):
		for index: int in range(catalog_filtered_results.size()):
			var record: Dictionary = catalog_filtered_results[index]
			if str(record.get("sourceId",record.get("name",""))) == _catalog_restore_id:
				catalog_page = index / catalog_page_size
				break
	_apply_catalog_page()
	_catalog_restore_id = ""
	if not saved.is_empty():
		_restore_catalog_scroll_for_open.call_deferred(category,float(saved.get("scroll",0)),catalog_icon_generation)
	catalog_details_active = false
	_fit_catalog_browser_layout()
	if card_result_label != null:
		card_result_label.text = "뽑기·합성 결과가 이곳에 표시됩니다"
	_refresh_card_controls()
	if category=="성물":
		if not is_instance_valid(relic_reference_view):
			relic_reference_view=preload("res://scripts/ui/relic_reference_view.gd").new()
			catalog_panel.add_child(relic_reference_view)
			relic_reference_view.configure(self)
		relic_reference_view.activate()
	if category in ["변신","마법인형"]:
		if not is_instance_valid(companion_detail_view):
			companion_detail_view=preload("res://scripts/ui/companion_detail_view.gd").new()
			add_child(companion_detail_view)
			companion_detail_view.configure(self)
		companion_detail_view.activate(category)
	if CARD_RULES.CATEGORIES.has(category):
		if not is_instance_valid(catalog_card_chrome):
			catalog_card_chrome=preload("res://scripts/ui/catalog_card_chrome.gd").new()
			add_child(catalog_card_chrome)
			catalog_card_chrome.configure(self)
		catalog_card_chrome.activate()
	if not catalog_results.is_empty() and SourceCardPresentation.native(catalog_results[0]):
		_restore_native_catalog_scroll(category, float(saved.get("scroll", 0)), catalog_icon_generation)

## The original 523 Change_WinTotal shows the owned cards; applying a card
## still goes through catalog_equip_requested (World._equip_catalog).
func open_primary_card_scroll(category: String, confirm: Callable) -> bool:
	_open_window(category, category, "")
	catalog_category = category
	if _open_original_change_window(category, confirm) and original_main_ui_controller.change_window_is_open():
		return true
	_close_workspace()
	return false


## A card slot of the original equipment window (변신/마법인형/성물 page):
## the category's card window for the worn card or the extra summon slot.
func open_card_slot(category: String, extra: bool) -> void:
	_open_window(category, category, "")
	catalog_category = category
	if not _open_original_change_window(category, Callable(), 11 if extra else 1): _open_catalog_browser(category)


func _open_original_change_window(category: String, apply_scroll: Callable = Callable(), slot: int = 0) -> bool:
	if not is_instance_valid(original_main_ui_controller) or not original_main_ui_controller.has_method("try_open_change_window"):return false
	var native: Dictionary
	if apply_scroll.is_valid() or slot>0:native=original_main_ui_controller.try_open_change_window(category,apply_scroll,slot)
	else:native=original_main_ui_controller.try_open_change_window(category)
	original_main_ui_status["change_window"]=native
	if not native.get("handled",false):return false
	_reset_catalog_drag()
	if is_instance_valid(companion_detail_view):companion_detail_view.deactivate()
	if is_instance_valid(catalog_card_chrome):catalog_card_chrome.deactivate()
	if pointer_transfer!=null:pointer_transfer.cancel()
	workspace.hide()
	_sync_screen_focus()
	return true

func _restore_catalog_scroll_for_open(category: String, scroll: float, generation: int) -> void:
	if catalog_category != category or catalog_icon_generation != generation or not catalog_panel.is_visible_in_tree(): return
	catalog_list.get_v_scroll_bar().value = scroll

func _restore_native_catalog_scroll(category: String, scroll: float, generation: int) -> void:
	# Container reparenting and icon-size changes settle after the first frame.
	# Restore the category view after that reflow, including zero for a new view.
	await get_tree().process_frame
	await get_tree().process_frame
	if catalog_category != category or catalog_icon_generation != generation or not catalog_panel.is_visible_in_tree(): return
	catalog_list.force_update_list_size()
	catalog_list.get_v_scroll_bar().value = scroll

func _build_catalog_panel() -> void:
	super._build_catalog_panel()
	var old: Node = catalog_panel.get_child(0)
	var col := VBoxContainer.new()
	catalog_panel.add_child(col)
	catalog_title.reparent(col)
	catalog_title.hide()
	item_filter_panel.reparent(col)
	item_filter_panel.hide()
	var top := HBoxContainer.new()
	col.add_child(top)
	catalog_search.reparent(top)
	catalog_search.placeholder_text = "이름 · 종류 검색"
	catalog_search.custom_minimum_size.y = 40
	rarity_filter = OptionButton.new()
	rarity_filter.name = "RarityFilter"
	for value: String in ["전체","일반","고급","희귀","영웅","전설","신화","유일"]:
		rarity_filter.add_item(value)
	rarity_filter.item_selected.connect(func(index: int) -> void:
		catalog_grade_filter=rarity_filter.get_item_text(index)
		item_grade_filter=catalog_grade_filter
		_refresh_catalog_list(catalog_search.text))
	top.add_child(rarity_filter)
	rarity_filter.hide()
	collection_slot_filter = OptionButton.new()
	collection_slot_filter.name = "EquipmentTypeFilter"
	collection_slot_filter.add_item("전체")
	for pair: Array in ITEM_SLOT_FILTERS:
		collection_slot_filter.add_item(str(pair[1]))
	collection_slot_filter.item_selected.connect(_select_catalog_group_index)
	top.add_child(collection_slot_filter)
	catalog_quickslot_button = UI.button("퀵슬롯 등록", _register_catalog_quickslot, Vector2(90, 40))
	catalog_quickslot_button.set_script(OptionAwakeningTouchButton)
	catalog_quickslot_button.name = "CatalogQuickslot"
	top.add_child(catalog_quickslot_button)
	collection_status = UI.label("",12,UI.MUTED)
	collection_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(collection_status)
	catalog_view_tabs = HBoxContainer.new()
	catalog_view_tabs.name = "CatalogCompactTabs"
	catalog_list_tab = UI.button("아이템 목록", func() -> void: _set_catalog_detail_view(false), Vector2(115, 34))
	catalog_details_tab = UI.button("선택 상세", func() -> void: _set_catalog_detail_view(true), Vector2(115, 34))
	catalog_view_tabs.add_child(catalog_list_tab)
	catalog_view_tabs.add_child(catalog_details_tab)
	card_fusion_tab = UI.button("합성", func() -> void: open_card_fusion(catalog_category), Vector2(85, 36))
	card_fusion_tab.name = "OpenCardFusion"
	card_awakening_tab = UI.button("각성", _request_option_awakening_open, Vector2(85, 36))
	card_awakening_tab.name = "OpenCardAwakening"
	catalog_view_tabs.add_child(card_fusion_tab)
	catalog_view_tabs.add_child(card_awakening_tab)
	col.add_child(catalog_view_tabs)
	catalog_view_tabs.hide()
	var body := HBoxContainer.new()
	body.add_theme_constant_override("separation",12)
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col.add_child(body)
	catalog_grade_column = VBoxContainer.new()
	catalog_grade_column.name = "CatalogGrades"
	catalog_grade_column.custom_minimum_size.x = 132
	body.add_child(catalog_grade_column)
	for grade_name: String in ["전체","유일","신화","전설","영웅","희귀","고급","일반"]:
		var grade_button := UI.button(grade_name,func() -> void:
			catalog_grade_filter = grade_name
			item_grade_filter = grade_name
			rarity_filter.select(["전체","일반","고급","희귀","영웅","전설","신화","유일"].find(grade_name))
			for key: String in catalog_grade_buttons: catalog_grade_buttons[key].button_pressed = key == grade_name
			_refresh_catalog_list(catalog_search.text),Vector2(124,44))
		grade_button.toggle_mode = true
		grade_button.add_theme_color_override("font_color",UI.grade(grade_name))
		catalog_grade_column.add_child(grade_button)
		catalog_grade_buttons[grade_name] = grade_button
	# Keep the implemented equipment route visible when the compact layout hides
	# the grade sidebar. Its label never promises an unimplemented card collection.
	equipment_collection_button = UI.button("장비 컬렉션",open_equipment_collections,Vector2(124,40))
	equipment_collection_button.name = "EquipmentCollectionShortcut"
	equipment_collection_button.tooltip_text = "장비 등록 컬렉션 열기 · 각인 구분 없음"
	top.add_child(equipment_collection_button)
	var left := VBoxContainer.new()
	catalog_body_left = left
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_child(left)
	catalog_list.reparent(left)
	catalog_list.custom_minimum_size = Vector2(0,0)
	catalog_list.max_columns = 4
	catalog_list.fixed_column_width = 120
	catalog_list.fixed_icon_size = Vector2i(94,116)
	catalog_list.icon_mode = ItemList.ICON_MODE_TOP
	catalog_list.max_text_lines = 2
	catalog_list.same_column_width = true
	catalog_list.add_theme_constant_override("v_separation",12)
	catalog_list.add_theme_constant_override("h_separation",8)
	catalog_list.add_theme_font_size_override("font_size",13)
	# Item icons (static PNG or animated CSB scene) are drawn by one
	# TextureRect per row cell on top of the list, all the same size.
	catalog_icon_layer = Control.new()
	catalog_icon_layer.name = "CatalogItemIcons"
	catalog_icon_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	catalog_icon_layer.clip_contents = true
	catalog_list.add_child(catalog_icon_layer)
	catalog_icon_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	catalog_list.get_v_scroll_bar().value_changed.connect(func(_value: float) -> void: _layout_catalog_icon_views())
	catalog_list.resized.connect(func() -> void: _layout_catalog_icon_views.call_deferred())
	var pager := HBoxContainer.new()
	pager.custom_minimum_size = Vector2(0, 40)
	pager.alignment = BoxContainer.ALIGNMENT_CENTER
	left.add_child(pager)
	for control: Control in [catalog_first_button,catalog_prev_button,catalog_page_label,catalog_next_button,catalog_last_button]:
		control.reparent(pager)
		control.custom_minimum_size.y = 34
	catalog_first_button.custom_minimum_size.x = 46
	catalog_prev_button.custom_minimum_size.x = 38
	catalog_page_label.custom_minimum_size.x = 64
	catalog_next_button.custom_minimum_size.x = 38
	catalog_last_button.custom_minimum_size.x = 46
	catalog_count.reparent(left)
	catalog_count.add_theme_font_size_override("font_size",11)
	var right_scroll := ScrollContainer.new()
	right_scroll.name = "CatalogActionsScroll"
	catalog_body_actions = right_scroll
	right_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_scroll.custom_minimum_size.x = 520
	right_scroll.size_flags_horizontal = Control.SIZE_FILL
	right_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	body.add_child(right_scroll)
	ReferenceSurfaces.catalog(self)
	var right := VBoxContainer.new()
	right.custom_minimum_size = Vector2(500,0)
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right_scroll.add_child(right)
	var preview_row := HBoxContainer.new()
	preview_row.name = "CatalogPreviewRow"
	# Keep art and description visible while the action column scrolls on phones.
	preview_row.custom_minimum_size.y = 190
	preview_row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right.add_child(preview_row)
	catalog_preview.reparent(preview_row)
	catalog_preview.custom_minimum_size = Vector2(180,0)
	catalog_preview.size_flags_horizontal = Control.SIZE_FILL
	catalog_preview.size_flags_vertical = Control.SIZE_EXPAND_FILL
	option_awakening_catalog_border = OptionAwakeningBorder.new()
	catalog_preview.add_child(option_awakening_catalog_border)
	option_awakening_catalog_border.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	option_awakening_catalog_border.configure("", false, _option_awakening_settings())
	catalog_detail.reparent(preview_row)
	catalog_detail.custom_minimum_size = Vector2(0,0)
	catalog_detail.fit_content = false
	catalog_detail.scroll_active = true
	catalog_detail.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	catalog_detail.size_flags_vertical = Control.SIZE_EXPAND_FILL
	catalog_detail.add_theme_font_size_override("normal_font_size",13)
	catalog_equip_button.reparent(right)
	catalog_equip_button.custom_minimum_size.y = 46
	catalog_equip_button.name = "ApplyCatalog"
	catalog_clear_button = UI.button("현재 적용 해제",func() -> void:
		if catalog_category != "아이템":
			var category: String = catalog_category
			FixedReview.request(self,"적용 해제",category+" 적용을 해제하시겠습니까?","해제",func(_count: int) -> void: catalog_equip_requested.emit(category,{})))
	catalog_clear_button.name = "ClearCatalog"
	right.add_child(catalog_clear_button)
	option_awakening_catalog_status = UI.label("", 12, UI.MUTED)
	option_awakening_catalog_status.name = "CatalogOptionAwakeningStatus"
	option_awakening_catalog_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	right.add_child(option_awakening_catalog_status)
	option_awakening_button = OptionAwakeningTouchButton.new()
	option_awakening_button.name = "OpenOptionAwakening"
	option_awakening_button.text = "옵션 각성"
	option_awakening_button.custom_minimum_size.y = 48
	option_awakening_button.pressed.connect(_request_option_awakening_open)
	right.add_child(option_awakening_button)
	# Card ownership is a new sidecar state; existing catalog/equip behavior is
	# preserved to avoid invalidating old playtest saves. No paid/free packs
	# exist yet: only debug builds can generate 11-card top-tier samples.
	card_controls = VBoxContainer.new()
	card_controls.name = "CardDrawFusionControls"
	right.add_child(card_controls)
	card_owned_label = UI.label("", 12, UI.MUTED)
	card_owned_label.name = "CardOwnershipSummary"
	card_owned_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	card_controls.add_child(card_owned_label)
	card_draw_button = UI.button("최상급팩 11회 뽑기 (검수 전용)", _request_card_pack_draw, Vector2(0, 42))
	card_draw_button.name = "CardTopPackDraw"
	card_controls.add_child(card_draw_button)
	var reveal_preview := UI.button("5개 등급 연출 비교 · 보상 없음", _preview_card_reveal_grades, Vector2(0,42))
	card_reveal_preview=reveal_preview
	card_controls.add_child(reveal_preview)
	card_fusion_grade_select = OptionButton.new()
	card_fusion_grade_select.name = "CardFusionGrade"
	card_fusion_grade_select.custom_minimum_size.y = 40
	for grade_name: String in ["일반", "고급", "희귀", "영웅", "전설", "신화"]:
		var target: String = str(CARD_RULES.FUSION_NEXT[grade_name])
		var percent: int = int(CARD_RULES.FUSION_WEIGHTS[grade_name]) / 100
		card_fusion_grade_select.add_item("%s → %s (%d%%)" % [grade_name, target, percent])
	card_fusion_grade_select.item_selected.connect(func(_index: int) -> void: _refresh_card_controls())
	card_controls.add_child(card_fusion_grade_select)
	card_fusion_button = UI.button("중복 카드 합성", _request_card_fusion, Vector2(0, 42))
	card_fusion_button.name = "CardFuseDuplicates"
	card_controls.add_child(card_fusion_button)
	card_result_label = UI.label("뽑기·합성 결과가 이곳에 표시됩니다", 12, UI.GOLD)
	card_result_label.name = "CardDrawFusionResult"
	card_result_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	card_controls.add_child(card_result_label)
	# Clearly marked playtest grants. Runtime inventory and item-ID logic remain
	# world-owned; the UI only emits requests and never writes inventory itself.
	catalog_test_toggle = UI.button("검수용 지급 도구",Callable(),Vector2(0,32))
	catalog_test_toggle.name = "CatalogTestToolsToggle"
	catalog_test_toggle.toggle_mode = true
	catalog_test_toggle.add_theme_font_size_override("font_size",11)
	right.add_child(catalog_test_toggle)
	catalog_test_tools = VBoxContainer.new()
	catalog_test_tools.name = "CatalogTestTools"
	right.add_child(catalog_test_tools)
	catalog_test_tools.hide()
	card_draw_button.reparent(catalog_test_tools)
	reveal_preview.reparent(catalog_test_tools)
	catalog_test_toggle.toggled.connect(func(enabled: bool) -> void: catalog_test_tools.visible = enabled and catalog_grant_tools_visible())
	catalog_test_tools.add_child(UI.label("테스트 아이템 지급",11,UI.GOLD))
	playtest_grant_button = UI.button("선택 아이템 1개 임시 지급",_request_playtest_catalog_grant,Vector2(0,42))
	playtest_grant_button.name = "PlaytestGrantSelected"
	catalog_test_tools.add_child(playtest_grant_button)
	playtest_grant_bulk_button = UI.button("선택 아이템 %d개 임시 지급" % PLAYTEST_BULK_AMOUNT,_request_playtest_catalog_grant.bind(PLAYTEST_BULK_AMOUNT),Vector2(0,42))
	playtest_grant_bulk_button.name = "PlaytestGrantSelectedBulk"
	catalog_test_tools.add_child(playtest_grant_bulk_button)
	playtest_aden_button = UI.button("아데나 1억 맞추기",_request_playtest_aden,Vector2(0,42))
	playtest_aden_button.name = "PlaytestAden"
	catalog_test_tools.add_child(playtest_aden_button)
	for scroll: String in ["무기 마법 주문서 (각인)","갑옷 마법 주문서 (각인)","장신구 마법 주문서 (각인)"]:
		var grant_name: String = scroll
		var grant := UI.button("테스트 " + grant_name.replace(" (각인)","") + " ×10",func() -> void:
			if catalog_grant_tools_visible(): playtest_catalog_grant_requested.emit(grant_name,10),Vector2(0,39))
		grant.name = "PlaytestScroll" + str(playtest_scroll_buttons.size())
		catalog_test_tools.add_child(grant)
		playtest_scroll_buttons.append(grant)
	old.queue_free()

func set_card_collection_state(value: Dictionary) -> void:
	if card_collection_state == value: return
	var previous_owned: Dictionary=card_collection_state.get("owned",{}).get(catalog_category,{})
	var next_owned: Dictionary=value.get("owned",{}).get(catalog_category,{})
	var reorder: bool=previous_owned!=next_owned
	card_collection_state = value.duplicate(true)
	var browser_visible: bool=is_instance_valid(catalog_panel) and catalog_panel.is_visible_in_tree()
	if reorder and browser_visible and active_section==catalog_category and CARD_RULES.CATEGORIES.has(catalog_category) and catalog_list!=null:
		_refresh_catalog_owned_order()
	if browser_visible:
		_refresh_card_controls()
		_refresh_option_awakening_markers()
	if is_instance_valid(original_main_ui_controller) and original_main_ui_controller.has_method("refresh_feature_window"):original_main_ui_controller.refresh_feature_window("card_fusion")
	if active_section == "card_fusion" and is_instance_valid(card_fusion_view) and not card_fusion_view.is_queued_for_deletion():
		card_fusion_view.set_collection_state(card_collection_state)
	elif browser_visible and active_section == catalog_category and CARD_RULES.CATEGORIES.has(catalog_category) and catalog_list != null:
		var selected_indices: PackedInt32Array = catalog_list.get_selected_items()
		if not selected_indices.is_empty() and selected_indices[0] < catalog_results.size():
			_on_catalog_item_selected(selected_indices[0])

func set_option_awakening_state(value: Dictionary) -> void:
	if option_awakening_state == value:
		return
	option_awakening_state = value.duplicate(true)
	_refresh_option_awakening_markers()
	_refresh_option_awakening_entry()

func source_option_awakening_is_open() -> bool:
	return active_section=="option_awakening" and is_instance_valid(original_main_ui_controller) \
		and original_main_ui_controller.has_method("feature_window_is_open") and original_main_ui_controller.feature_window_is_open("option_awakening")

func set_option_awakening_view(snapshot: Dictionary) -> void:
	if not bool(snapshot.get("ok", false)):
		if active_section == "option_awakening" and is_instance_valid(option_awakening_view):
			option_awakening_view.set_snapshot(snapshot)
		show_message(str(snapshot.get("error", "각성 정보를 확인할 수 없습니다.")))
		return
	var category: String = str(snapshot.get("category", ""))
	var target_id: String = str(snapshot.get("target_id", ""))
	var same_target: bool = category == str(option_awakening_snapshot.get("category", "")) and target_id == str(option_awakening_snapshot.get("target_id", ""))
	option_awakening_snapshot = snapshot.duplicate(true)
	if same_target and source_option_awakening_is_open():
		var updated: Dictionary=original_main_ui_controller.feature_window("option_awakening").apply_snapshot(snapshot)
		original_main_ui_status["option_awakening_window"]=updated
		if updated.get("ok",false):return
	if active_section == "option_awakening" and is_instance_valid(option_awakening_view) and not option_awakening_view.is_queued_for_deletion() and same_target:
		option_awakening_view.collection_catalog=catalog_data
		option_awakening_view.collection_ownership=card_collection_state
		option_awakening_view.set_snapshot(snapshot)
		option_awakening_view.apply_settings(_option_awakening_settings())
		return
	if CARD_RULES.CATEGORIES.has(active_section):
		option_awakening_source_detail = catalog_details_active
	_open_window("option_awakening", category + " 옵션 각성", "")
	if _open_original_feature("option_awakening",[option_awakening_snapshot]):return
	var view: Control = OptionAwakeningView.new()
	view.collection_catalog=catalog_data;view.collection_ownership=card_collection_state;view.collection_scroll_host=workspace
	option_awakening_view = view
	workspace.mount(view)
	view.configure(snapshot, _option_awakening_settings())
	view.feed_requested.connect(func(materials: Dictionary) -> void:
		option_awakening_feed_requested.emit(category, target_id, materials))
	view.attempt_requested.connect(func() -> void:
		option_awakening_attempt_requested.emit(category, target_id))
	for scroll_name: String in ["AwakeningContentScroll", "AwakeningInfoScroll", "AwakeningConfirmationScroll"]:
		var scroll: ScrollContainer = view.find_child(scroll_name, true, false) as ScrollContainer
		if scroll != null:
			workspace.register_scroll_drag(scroll, scroll)

func is_option_awakening_busy() -> bool:
	# The form locks its own submission before emitting. Do not include that
	# lock here: World's transaction guard must accept the request just emitted.
	return source_awakening_result_is_open() or (is_instance_valid(option_awakening_reveal) and not option_awakening_reveal.is_queued_for_deletion())

func source_awakening_result_is_open() -> bool:
	return is_instance_valid(original_main_ui_controller) and original_main_ui_controller.has_method("feature_window_is_open") and original_main_ui_controller.feature_window_is_open("awakening_result")

func present_source_awakening_result(card: Dictionary, outcome: Dictionary, settings: Dictionary) -> bool:
	if not is_instance_valid(original_main_ui_controller) or not original_main_ui_controller.has_method("try_open_overlay_window"): return false
	var opened: Dictionary = original_main_ui_controller.try_open_overlay_window("awakening_result", [card, outcome, settings])
	original_main_ui_status["awakening_result_window"] = opened
	return opened.get("ok", false)

func present_option_awakening_result(record: Dictionary, result: Dictionary, settings: Dictionary = {}) -> void:
	if is_option_awakening_busy() or not bool(result.get("ok", false)) or not result.get("success") is bool:
		return
	# A saved result is supplied by World. This view never rolls or consumes.
	var outcome: Dictionary = result.duplicate(true)
	var snapshot: Dictionary = outcome.get("snapshot", option_awakening_snapshot) as Dictionary
	outcome["category"] = str(outcome.get("category", snapshot.get("category", record.get("category", ""))))
	if not outcome.has("bonus_lines") and bool(outcome.get("success", false)):
		outcome["bonus_lines"] = snapshot.get("applied_options", [])
	if not outcome.has("message"):
		outcome["message"] = "옵션 각성이 완료되었습니다." if bool(outcome.get("success", false)) else "각성에 실패했습니다. 경험치 %d가 남았습니다." % int(snapshot.get("experience", 0))
	if present_source_awakening_result(record, outcome, _option_awakening_settings() if settings.is_empty() else settings):
		return
	var layer := CanvasLayer.new()
	layer.name = "OptionAwakeningRevealLayer"
	layer.layer = 112
	add_child(layer)
	var stage: Control = OptionAwakeningReveal.new()
	option_awakening_reveal = stage
	layer.add_child(stage)
	stage.finished.connect(func() -> void:
		option_awakening_reveal = null
		layer.queue_free()
		_refresh_option_awakening_entry())
	stage.present(record, outcome, _option_awakening_settings() if settings.is_empty() else settings)
	_refresh_option_awakening_entry()

func _option_awakening_settings() -> Dictionary:
	var value: Variant = get_parent().get("presentation_settings") if get_parent() != null else {}
	return value as Dictionary if value is Dictionary else {}

func apply_option_awakening_settings(settings: Dictionary) -> void:
	if is_instance_valid(option_awakening_catalog_border):
		option_awakening_catalog_border.apply_settings(settings)
	if is_instance_valid(option_awakening_view) and not option_awakening_view.is_queued_for_deletion():
		option_awakening_view.apply_settings(settings)

func _option_awakening_card_state(category: String, record: Dictionary) -> Dictionary:
	var categories: Dictionary = option_awakening_state.get("cards", {}) as Dictionary
	var cards: Dictionary = categories.get(category, {}) as Dictionary
	return cards.get(CARD_RULES.card_id(record), {}) as Dictionary

func _refresh_option_awakening_markers() -> void:
	if not is_instance_valid(catalog_panel) or not catalog_panel.is_visible_in_tree():return
	if catalog_list == null or not CARD_RULES.CATEGORIES.has(catalog_category): return
	var owned: Dictionary = (card_collection_state.get("owned", {}) as Dictionary).get(catalog_category, {}) as Dictionary
	var spare: Dictionary = (card_collection_state.get("spare", {}) as Dictionary).get(catalog_category, {}) as Dictionary
	var background_alpha: float=.17 if catalog_category=="성물" else .08
	for index: int in range(mini(catalog_results.size(), catalog_list.item_count)):
		var record: Dictionary = catalog_results[index]
		var identity: String = CARD_RULES.card_id(record)
		var acquired: bool=owned.has(identity)
		catalog_list.set_item_metadata(index,identity)
		catalog_list.set_item_icon(index,CardOwnership.icon_for(record,acquired))
		catalog_list.set_item_icon_modulate(index,Color.WHITE if acquired or CardOwnership.original_current(record) else CardOwnership.UNOWNED_ICON_TINT)
		catalog_list.set_item_custom_bg_color(index,Color(UI.grade(str(record.get("grade","일반"))),background_alpha) if acquired else Color(.2,.2,.2,.04))
		var duplicates: int = maxi(0, int(spare.get(identity, 0)))
		var copies: int = (1 if owned.has(identity) else 0) + duplicates
		var awakened: bool = bool(_option_awakening_card_state(catalog_category, record).get("awakened", false))
		var title: String = str(record.get("name", ""))
		catalog_list.set_item_text(index, ("%s%s\n보유 %d장 · 중복 %d" % ["[각성] " if awakened else "", title, copies, duplicates]) if copies > 0 else title + "\n미보유")
		catalog_list.set_item_tooltip(index, "%s · %s · 총 %d장 · 합성/각성 재료 %d장" % [str(record.get("grade", "")), title, copies, duplicates])
	if is_instance_valid(companion_detail_view) and companion_detail_view.active:
		companion_detail_view.decorate_roster(true)
	if is_instance_valid(catalog_card_chrome):catalog_card_chrome.refresh()

func _refresh_option_awakening_entry() -> void:
	if not is_instance_valid(option_awakening_button):
		return
	var category_valid: bool = CARD_RULES.CATEGORIES.has(catalog_category)
	option_awakening_button.visible = category_valid
	option_awakening_catalog_status.visible = category_valid
	var record: Dictionary = selected_catalog_record
	var grade_name: String = str(record.get("grade", ""))
	var eligible: bool = category_valid and not record.is_empty() and grade_name in ["영웅", "전설", "신화", "유일"]
	var owned: Dictionary = (card_collection_state.get("owned", {}) as Dictionary).get(catalog_category, {}) as Dictionary
	var acquired: bool = owned.has(CARD_RULES.card_id(record)) if not record.is_empty() else false
	var progress: Dictionary = _option_awakening_card_state(catalog_category, record)
	var awakened: bool = category_valid and bool(progress.get("awakened", false))
	option_awakening_catalog_border.configure(grade_name, awakened, _option_awakening_settings())
	option_awakening_button.disabled = not eligible or not acquired or is_option_awakening_busy() or is_card_reveal_busy() or is_enhancement_presenting()
	option_awakening_button.text = "[각성] 옵션 확인" if awakened else "옵션 각성"
	if not eligible:
		option_awakening_catalog_status.text = "영웅 이상 카드부터 옵션 각성을 진행할 수 있습니다."
	elif not acquired:
		option_awakening_catalog_status.text = "카드를 획득하면 옵션 각성을 진행할 수 있습니다."
	elif awakened:
		option_awakening_catalog_status.text = "[각성] 완료 · 지원 옵션과 각성 표식 적용"
	else:
		option_awakening_catalog_status.text = "각성 경험치 %d / 100 · 중복 카드로 충전" % int(progress.get("experience", 0))
	option_awakening_button.tooltip_text = option_awakening_catalog_status.text

func _request_option_awakening_open() -> void:
	_refresh_option_awakening_entry()
	if not CARD_RULES.CATEGORIES.has(catalog_category): return
	if selected_catalog_record.is_empty():
		show_message("각성할 카드를 도감에서 먼저 선택해 주세요.")
		return
	if option_awakening_button.disabled:
		show_message(option_awakening_catalog_status.text)
		return
	option_awakening_open_requested.emit(catalog_category, CARD_RULES.card_id(selected_catalog_record))

func set_card_draw_fusion_result(category: String, result_text: String) -> void:
	if category == catalog_category and card_result_label != null:
		card_result_label.text = result_text
	if active_section == "card_fusion" and is_instance_valid(card_fusion_view):
		card_fusion_view.set_result(category, result_text)

func is_card_reveal_busy() -> bool:
	return is_instance_valid(card_reveal_stage)

func _new_card_reveal_stage() -> Control:
	var layer := CanvasLayer.new()
	layer.name = "CardRevealLayer"
	layer.layer = 100
	add_child(layer)
	var stage: Control = CARD_REVEAL.new()
	var settings: Dictionary = get_parent().presentation_settings
	stage.reduced_motion = bool(settings.get("reduced_motion",false))
	stage.intensity_scale = clampf(float(settings.get("impact_intensity",0.85)),0.0,1.5)
	stage.detail_scale = 0.6 if str(settings.get("effect_detail","full")) == "low" else 1.0
	card_reveal_stage = stage
	layer.add_child(stage)
	stage.finished.connect(func() -> void:
		card_reveal_stage = null
		layer.queue_free()
		if stage.fusion: set_fusion_result_covered(false)
		_refresh_card_controls())
	return stage

func _preview_card_reveal_grades() -> void:
	if not catalog_grant_tools_visible() or is_card_reveal_busy():
		return
	_new_card_reveal_stage().present_showcase()

## Reveal the committed skill cards (already saved in the skill card deck).
## The debit and grant stay with the draw owner and never run again while a
## card is being opened.
func present_skill_card_draw(results: Array, title: String = "스킬 카드 뽑기") -> void:
	if is_card_reveal_busy(): return
	# One common boundary for accepted skill results, including a cash box
	# which does not pass through the native ticket owner. This interval is
	# nested in a ticket / direct market handoff when one exists.
	var started := FRAME_HITCH.now()
	_present_skill_results(results,title)
	FRAME_HITCH.detail("card.skill_reveal_setup",started)

func _present_skill_results(results: Array, title: String) -> void:
	var cards: Array[Dictionary] = []
	var skill_cards: RefCounted = get_parent().skill_cards523
	for result: Dictionary in results:
		var spell: Dictionary = skill_cards.card(int(result.get("source_buff_card_id", 0)))
		if spell.is_empty(): continue
		var card: Dictionary = result.duplicate()
		card["name"] = skill_cards.card_name(int(spell.ID))
		card["grade"] = skill_cards.grade_name(int(spell.GradeID))
		card["grade_id"] = int(spell.GradeID)
		card["spell_class_id"] = int(spell.get("SpellClassID",0))
		cards.append(card)
	if cards.is_empty(): return
	# The bag key of a pack carries identity markers ("· 원본#…", "· 상점#…"): the
	# window title shows the plain name only.
	title = RegEx.create_from_string(" · (원본|상점)#\\d+").sub(title, "", true).strip_edges()
	if _present_original_gacha(cards,"스킬 카드",title,Callable()): return
	_present_skill_draw_page(cards, 0)

func _present_skill_draw_page(cards: Array[Dictionary], start: int) -> void:
	# Nine fit the existing landscape and portrait grids without clipping.
	const PER_PAGE: int = 9
	var next: int = mini(start + PER_PAGE, cards.size())
	var stage: Control = _new_card_reveal_stage()
	var no_candidates: Array[Texture2D] = []
	stage.present(cards.slice(start,next), no_candidates, "스킬 카드")
	if cards.size() > PER_PAGE:
		stage.title_label.text += " · %d / %d" % [start / PER_PAGE + 1, ceili(float(cards.size()) / PER_PAGE)]
	if next < cards.size():
		(stage.board.get_node("ConfirmReveal") as Button).text = "다음"
		stage.finished.connect(_present_skill_draw_page.bind(cards, next), CONNECT_ONE_SHOT)

func present_card_reveal(category: String, awarded: Dictionary, is_fusion: bool) -> void:
	if is_card_reveal_busy() or not bool(awarded.get("ok",false)):
		return
	# Resolve stable IDs against the current game's catalog. No preview rerolls,
	# catalog writes, material consumption or inventory awards occur here.
	var catalog: Array = catalog_data.get(category,[]) as Array
	var by_id: Dictionary = {}
	var candidates: Array[Texture2D] = []
	var candidate_paths: Array[String] = []
	var source_candidate_records: Array = []
	for raw: Variant in catalog:
		if not raw is Dictionary:
			continue
		var record: Dictionary = raw as Dictionary
		by_id[CARD_RULES.card_id(record)] = record
		if SourceCardPresentation.native(record):
			# Native reel images resolve from their original record identities.
			source_candidate_records.append(record)
			continue
		var path: String = str(record.get("image_path",""))
		if not path.is_empty():
			candidate_paths.append(path)
	# The reel used to show the first 8 catalog cards every time, and every card
	# shared the same order, so "모두 뒤집기" spun identical candidates in sync.
	# Sample a random subset; each card shuffles its own copy in the stage.
	candidate_paths.shuffle()
	source_candidate_records.shuffle()
	if source_candidate_records.size() > 16:
		source_candidate_records.resize(16)
	for path: String in candidate_paths:
		if candidates.size() >= 16:
			break
		if preload("res://scripts/resources/retired_assets.gd").usable(path):
			var texture: Texture2D = load(path) as Texture2D
			if texture != null:
				candidates.append(texture)
	var raw_awards: Array = (awarded.get("results",[]) as Array).duplicate() if (not is_fusion or bool(awarded.get("batch",false))) else [awarded.get("result",{})]
	var bonus: Dictionary = awarded.get("pity_reward",{}) as Dictionary
	if not bonus.is_empty():
		raw_awards.append(bonus.merged({"pity_reward":true}))
	var views: Array[Dictionary] = []
	for raw: Variant in raw_awards:
		if raw is Dictionary and not (raw as Dictionary).is_empty():
			var result: Dictionary = raw as Dictionary
			views.append((by_id.get(str(result.get("id","")),{}) as Dictionary).merged(result,true).duplicate(true))
	if views.is_empty():
		if is_fusion: set_fusion_result_covered(false)
		return
	var success: bool = bool(awarded.get("success", false))
	var pack: RefCounted=original_main_ui_controller.get("_pack") if is_instance_valid(original_main_ui_controller) else null
	# Every tapped card in this result shares the same grade textures. Read
	# them on demand. The gacha window also scopes its candidate portraits
	# to a single synchronous Open All call through the same bound dictionary.
	var reel_data: Dictionary = {}
	var effect: Callable = CARD_REVEAL.play_result_cell.bind(category, is_fusion, success,
		source_candidate_records, get_parent().presentation_settings,pack,reel_data)
	if is_fusion and _present_original_fusion(views, category, success, effect): return
	if not is_fusion and _present_original_gacha(views, category, str(awarded.get("title","")), effect, reel_data): return
	# While the original UI is in use the TWILIGHT CardRevealStage never stands
	# in for the original result window (user rule 2026-12-08); the result is
	# already recorded, only its presentation is refused with the reason.
	if requires_original_inventory_ui():
		_report_original_window_unavailable("카드 합성 결과" if is_fusion else "카드 뽑기 결과", {"code":CARD_REVEAL_FALLBACK.last})
		if is_fusion: set_fusion_result_covered(false)
		_refresh_card_controls()
		return
	var stage: Control = _new_card_reveal_stage()
	stage.present(views,candidates,category,is_fusion,success,source_candidate_records.duplicate(true),pack)

## 합성 결과 in the original 523 Change_Fusion_All window (UI pack only). A
## hidden guard holds card_reveal_stage while it is open, so the busy rule is
## the stage's own; false keeps the existing CardRevealStage.
func _present_original_fusion(views: Array[Dictionary], category: String, success: bool, effect: Callable) -> bool:
	var refused: Dictionary = _original_card_window_refusal("fusion_result")
	if not refused.is_empty():
		_note_card_reveal_fallback("fusion", refused)
		return false
	var guard := Control.new()
	guard.name = "OriginalFusionRevealGuard"
	guard.visible = false
	guard.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(guard)
	card_reveal_stage = guard
	var release := func() -> void:
		if card_reveal_stage == guard: card_reveal_stage = null
		if is_instance_valid(guard): guard.queue_free()
		set_fusion_result_covered(false)
		_refresh_card_controls()
	var native: Dictionary = original_main_ui_controller.try_open_overlay_window("fusion_result",[views,category,success,release,effect])
	original_main_ui_status["fusion_result_window"] = native
	if native.get("handled",false):
		set_fusion_result_covered(true)
		CARD_REVEAL_FALLBACK.last = ""
		_probe_card_cells("fusion_result")
		return true
	_note_card_reveal_fallback("fusion", native)
	card_reveal_stage = null
	guard.queue_free()
	return false

func set_fusion_result_covered(covered: bool) -> void:
	if not is_instance_valid(original_main_ui_controller) or not original_main_ui_controller.has_method("feature_window"):return
	var setup: RefCounted=original_main_ui_controller.feature_window("card_fusion")
	if setup!=null:setup.set_reveal_covered(covered)

## 카드 뽑기 결과 in the original 523 BM_Gacha window (UI pack only), with
## the same hidden busy guard as the fusion result; false keeps the existing
## CardRevealStage.
const CARD_REVEAL_FALLBACK = preload("res://scripts/ui/card_reveal_fallback_note.gd")

func _note_card_reveal_fallback(window: String, reason: Dictionary) -> void:
	var parts: PackedStringArray = [window, str(reason.get("code", reason.get("error", "unknown")))]
	var member: String = str(reason.get("member", ""))
	if not member.is_empty(): parts.append(member.get_file())
	var details: Variant = reason.get("details", reason.get("offset", null))
	if details is Array and not (details as Array).is_empty(): parts.append(str((details as Array)[0]))
	elif details != null: parts.append(str(details))
	CARD_REVEAL_FALLBACK.last = ":".join(parts).replace(" ", "_").left(160)
	FRAME_HITCH.count("ui.card_reveal_fallback")
	print("ORIGINAL_UI_FALLBACK ", JSON.stringify({"window":window, "reason":reason.duplicate(true), "ui_addon_sha256":OS.get_environment("TWILIGHT_SOURCE_UI_SHA256")}).left(2000))

## Once per run: the first opened result cell's grade frame as drawn
## (card_reveal_fallback_note.cell, heartbeat "card_cell").
func _probe_card_cells(key: String) -> void:
	if not CARD_REVEAL_FALLBACK.cell.is_empty() or not original_main_ui_controller.has_method("feature_window"): return
	var window: Variant = original_main_ui_controller.feature_window(key)
	var scene: Variant = window.get("_scene") if window is Object else null
	if scene is Node: CARD_REVEAL_FALLBACK.probe(scene)

func _original_card_window_refusal(key: String) -> Dictionary:
	if not is_instance_valid(original_main_ui_controller): return {"code":"source_ui_not_bound_yet"}
	if not original_main_ui_controller.has_method("try_open_overlay_window"): return {"code":"source_overlay_window_unsupported"}
	if original_main_ui_controller.has_method("_configure_feature_window"):
		var configured: Dictionary = original_main_ui_controller.call("_configure_feature_window", key)
		if not configured.get("ok", false): return configured
	return {}

# Scope repeat to the synchronous activation that produced this reveal.
# A shop draw, quickslot or later animation cannot inherit a slot.
var _active_bag_slot: String=""
var _replacing_gacha: bool=false

func activate_original_bag_slot(reference: String) -> void:
	var previous:=_active_bag_slot
	_active_bag_slot=reference
	inventory_item_activated.emit(reference)
	_active_bag_slot=previous

# The normal inventory transaction refuses a second draw while a result is
# open. Lend it the guard only for this synchronous activation. Do not tear
# down the settled cards until a new, committed reveal arrives.
func retry_original_pack(reference: String, guard_id: int) -> bool:
	if _replacing_gacha or not original_gacha_reveal_open() or card_reveal_stage.get_instance_id()!=guard_id:
		return false
	var previous:=card_reveal_stage
	_replacing_gacha=true
	card_reveal_stage=null
	activate_original_bag_slot(reference)
	_replacing_gacha=false
	if not is_instance_valid(card_reveal_stage):
		if is_instance_valid(previous) and not previous.is_queued_for_deletion():
			card_reveal_stage=previous
		return false
	return true

func _present_original_gacha(views: Array[Dictionary], category: String, title: String, effect: Callable, reel_data: Dictionary={}) -> bool:
	var refused: Dictionary = _original_card_window_refusal("card_gacha_result")
	if not refused.is_empty():
		_note_card_reveal_fallback("gacha", refused)
		return false
	if _replacing_gacha:
		original_main_ui_controller.feature_window("card_gacha_result").close()
	# The draw screen opens over the bag it was used from; the bag stays open
	# below it (only its item popup closes) and the toast of the grant is cleared.
	if original_main_ui_controller.has_method("close_item_tooltip"):original_main_ui_controller.close_item_tooltip()
	_clear_message()
	var guard := Control.new()
	guard.name = "OriginalGachaRevealGuard"
	guard.set_meta("original_gacha_reveal",true)
	if not _active_bag_slot.is_empty():guard.set_meta("original_bag_slot",_active_bag_slot)
	guard.visible = false
	guard.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(guard)
	card_reveal_stage = guard
	if _notice_left > 0.0:
		original_main_ui_controller.hide_loot_notice()
		_notice_left = 0.0
	# The window's on_closed runs this. It captures the guard's instance id,
	# not the node: a guard already freed (HUD/world torn down while the
	# result window was open) made the engine report "Lambda capture at index
	# 0 was freed" on that call, before any validity check could run.
	var guard_id: int = guard.get_instance_id()
	var release := func() -> void:
		var stage: Object = instance_from_id(guard_id)
		if is_instance_valid(card_reveal_stage) and card_reveal_stage.get_instance_id() == guard_id: card_reveal_stage = null
		if is_instance_valid(stage): (stage as Node).queue_free()
		_refresh_card_controls()
	var native: Dictionary = original_main_ui_controller.try_open_overlay_window("card_gacha_result",[views,category,title,release,effect,reel_data])
	original_main_ui_status["card_gacha_result_window"] = native
	if native.get("handled",false):
		CARD_REVEAL_FALLBACK.last = ""
		_probe_card_cells("card_gacha_result")
		return true
	_note_card_reveal_fallback("gacha", native)
	card_reveal_stage = null
	guard.queue_free()
	return false

## True while the original 카드 뽑기 window (BM_Gacha) is open.
func original_gacha_reveal_open() -> bool:
	return is_instance_valid(card_reveal_stage) and card_reveal_stage.has_meta("original_gacha_reveal")

func _clear_message() -> void:
	message_label.text=""
	message_time=0.0
	if is_instance_valid(original_main_ui_controller) and original_main_ui_controller.has_method("refresh_system_message"):
		original_main_ui_status["system_message"]=original_main_ui_controller.refresh_system_message()

func _refresh_card_controls() -> void:
	if not is_instance_valid(catalog_panel) or not catalog_panel.is_visible_in_tree():return
	if is_instance_valid(companion_detail_view):companion_detail_view.refresh()
	if is_instance_valid(relic_reference_view):relic_reference_view.refresh_state()
	ReferenceSurfaces.refresh_grade_counts(self)
	_refresh_option_awakening_entry()
	if card_controls == null or card_fusion_grade_select == null:
		return
	var category: String = catalog_category
	card_controls.visible = CARD_RULES.CATEGORIES.has(category)
	# Free test draws are review tools: debug/twilight_dev_ui builds only
	# (2026-11-20). The playtest card collection itself is unchanged.
	card_draw_button.visible=card_controls.visible and developer_tools_visible()
	card_reveal_preview.visible=card_controls.visible and developer_tools_visible()
	if not card_controls.visible:
		return
	var all_owned: Dictionary = card_collection_state.get("owned", {}) as Dictionary
	var category_owned: Dictionary = all_owned.get(category, {}) as Dictionary
	var all_spare: Dictionary = card_collection_state.get("spare", {}) as Dictionary
	var category_spare: Dictionary = all_spare.get(category, {}) as Dictionary
	var total_spares: int = 0
	for identity: String in category_spare:
		total_spares += maxi(0, int(category_spare[identity]))
	var all_pity: Dictionary = card_collection_state.get("pity", {}) as Dictionary
	var category_pity: Dictionary = all_pity.get(category, {}) as Dictionary
	card_owned_label.text = "보유 총 %d장 (%d종) · 합성 중복 %d장 · 희귀→영웅 실패 %d/20 · 영웅→전설 실패 %d/20" % [
		category_owned.size() + total_spares, category_owned.size(), total_spares,
		int(category_pity.get("희귀", 0)), int(category_pity.get("영웅", 0))
	]
	var grade_index: int = card_fusion_grade_select.selected
	if grade_index < 0:
		card_fusion_button.disabled = true
		return
	var source_grades: Array[String] = ["일반", "고급", "희귀", "영웅", "전설", "신화"]
	var grade_name: String = source_grades[clampi(grade_index, 0, source_grades.size() - 1)]
	var available: int = 0
	var seen: Dictionary = {}
	category_spare = _fusion_spares(category)
	for raw: Variant in catalog_data.get(category, []) as Array:
		if not (raw is Dictionary):
			continue
		var record: Dictionary = raw as Dictionary
		if str(record.get("grade", "")) != grade_name:
			continue
		var identity: String = CARD_RULES.card_id(record)
		if identity.is_empty() or seen.has(identity):
			continue
		seen[identity] = true
		available += maxi(0, int(category_spare.get(identity, 0)))
	var required: int = int(CARD_RULES.FUSION_MATERIALS[grade_name])
	card_fusion_button.text = "%s 중복 %d/%d장 합성" % [grade_name, available, required]
	card_fusion_button.disabled = available < required

func _request_card_pack_draw() -> void:
	if developer_tools_visible() and CARD_RULES.CATEGORIES.has(catalog_category):
		card_pack_draw_requested.emit(catalog_category)

## The copies a fusion may spend (card_fusion523.gd).
func _fusion_spares(category: String) -> Dictionary:
	return preload("res://scripts/cards/card_fusion523.gd").free_spares(card_collection_state.get("spare",{}).get(category,{}),card_collection_state.get("source_card_receipts",[]),category)

func _request_card_fusion() -> void:
	if card_fusion_grade_select == null or not CARD_RULES.CATEGORIES.has(catalog_category): return
	if card_fusion_button.disabled: return
	var grades: Array[String] = ["일반", "고급", "희귀", "영웅", "전설", "신화"]
	var grade_name: String = grades[clampi(card_fusion_grade_select.selected, 0, grades.size() - 1)]
	_confirm_card_fusion_request(catalog_category, grade_name)

func source_fusion_progress(category:String,grade:String)->Dictionary:
	var host:Node=get_parent()
	return host.call("source_fusion_progress",category,grade) if host!=null and host.has_method("source_fusion_progress") else {}

func _claim_source_fusion_reward(category:String,grade:String)->Dictionary:
	var host:Node=get_parent()
	if host==null or not host.has_method("claim_source_fusion_reward"):return {"ok":false,"message":"원본 합성 보상 자료 없음"}
	var result:Dictionary=host.call("claim_source_fusion_reward",category,grade)
	if not result.get("ok",false):show_message(str(result.get("message","합성 시도 보상을 받을 수 없습니다")))
	return result

func _confirm_card_fusion_request(category: String, grade_name: String, selection: Array[String] = []) -> void:
	if not CARD_RULES.CATEGORIES.has(category) or not CARD_RULES.FUSION_MATERIALS.has(grade_name) or is_card_reveal_busy(): return
	var required: int = int(CARD_RULES.FUSION_MATERIALS[grade_name])
	# Like the 11-card draw, several fusions can run at once (up to 10).
	var available: int = 0
	var seen: Dictionary = {}
	var category_spare: Dictionary = _fusion_spares(category)
	for raw: Variant in catalog_data.get(category,[]) as Array:
		if not raw is Dictionary or str((raw as Dictionary).get("grade","")) != grade_name: continue
		var identity: String = CARD_RULES.card_id(raw as Dictionary)
		if identity.is_empty() or seen.has(identity): continue
		seen[identity] = true
		available += maxi(0,int(category_spare.get(identity,0)))
	if available < required:
		show_message("같은 등급의 중복 카드 %d장이 필요합니다" % required)
		return
	if not selection.is_empty(): available = mini(available,selection.size())
	var batch_limit: int = mini(available / required,CARD_RULES.MAX_FUSION_BATCH)
	if batch_limit<1:return
	var rules := "최초 획득 1장은 보존됩니다.\n실패하면 같은 등급 카드 1장을 획득합니다."
	var body := "%s %s 중복 카드 %d장을 소모하시겠습니까?\n%s" % [category,grade_name,required,rules]
	if $Root.get_node_or_null("TwilightConfirmation") != null: return
	var commit := func(count: int) -> void:
		var attempts: int = clampi(count,1,batch_limit)
		if selection.is_empty():
			card_fusion_requested.emit(category,grade_name,attempts)
		else:
			get_parent()._on_card_fusion_requested(category,grade_name,attempts,selection.slice(0,attempts*required))
	var review := func(count: int) -> void:
		var detail: String = body if count == 1 else "%s %s 합성 %d회 · 중복 카드 총 %d장\n%s" % [category,grade_name,count,count*required,rules]
		confirm_source_action("카드 합성",detail,"합성",func(_confirmed: int) -> void: commit.call(count))
	if batch_limit == 1:
		review.call(1)
		return
	if is_instance_valid(original_main_ui_controller) and original_main_ui_controller.has_method("try_open_quantity") and original_main_ui_controller.try_open_quantity(batch_limit,review).get("handled",false):
		return
	body += "\n합성 횟수를 선택하세요 (최대 %d회 · 1회당 %d장)." % [batch_limit,required]
	confirm_action("카드 합성",body,"합성",commit,batch_limit,false,func(count: int) -> String: return "%s %s 합성 %d회 · 중복 카드 총 %d장\n%s" % [category,grade_name,count,count*required,rules])

func _reset_catalog_drag() -> void:
	catalog_drag_touch = -1
	catalog_drag_mouse = false
	catalog_drag_index = -1
	catalog_drag_ready = false
	if is_instance_valid(catalog_drag_icon): catalog_drag_icon.hide()

func _inside_catalog_control(control: Control, canvas_point: Vector2) -> bool:
	if not is_instance_valid(control) or not control.is_visible_in_tree(): return false
	var local: Vector2 = control.get_global_transform_with_canvas().affine_inverse() * canvas_point
	return Rect2(Vector2.ZERO, control.size).has_point(local)

func _begin_catalog_drag(point: Vector2, touch_index: int, is_mouse: bool) -> void:
	if catalog_list == null or not _inside_catalog_control(catalog_list, point): return
	var local: Vector2 = catalog_list.get_global_transform_with_canvas().affine_inverse() * point
	var index: int = catalog_list.get_item_at_position(local, true)
	if index < 0 or index >= catalog_results.size(): return
	catalog_drag_touch = touch_index
	catalog_drag_mouse = is_mouse
	catalog_drag_index = index
	catalog_drag_origin = point
	catalog_drag_position = point
	catalog_drag_ready = false

func _continue_catalog_drag(point: Vector2) -> void:
	if catalog_drag_index < 0: return
	catalog_drag_position = point
	var delta: Vector2 = point - catalog_drag_origin
	if not catalog_drag_ready and delta.length() > 22.0 and delta.x > absf(delta.y) * 1.15:
		catalog_drag_ready = true
		var record: Dictionary = catalog_results[catalog_drag_index] as Dictionary
		var path: String = str(record.get("image_path", ""))
		var art: Texture2D = load(path) as Texture2D if not path.is_empty() and preload("res://scripts/resources/retired_assets.gd").usable(path) else null
		if catalog_category == "아이템":
			art = UI.item_icon(record, str(record.get("name", "")), item_image_index.get("아이템", {}))
		if SourceCardPresentation.native(record):
			art=CardOwnership.icon_for(record,card_collection_state.get("owned",{}).get(catalog_category,{}).get(CARD_RULES.card_id(record),false)==true)
		catalog_drag_icon.texture = art
		catalog_drag_icon.show()
	if catalog_drag_ready:
		catalog_drag_icon.position = point - Vector2(38, 38)

func _end_catalog_drag(point: Vector2) -> void:
	var index: int = catalog_drag_index
	var delta: Vector2 = point - catalog_drag_origin
	var can_apply: bool = catalog_drag_ready and _inside_catalog_control(catalog_equip_button, point)
	_reset_catalog_drag()
	if can_apply and index >= 0 and index < catalog_results.size():
		_select_catalog_index(index)
		if not catalog_equip_button.disabled:
			_equip_selected_catalog()
		if catalog_view_tabs.visible:
			_set_catalog_detail_view(true)
		get_viewport().set_input_as_handled()

func _input(event: InputEvent) -> void:
	# Preserve normal left/right swipe scrolling, taps, input focus and all World actions.
	if not is_instance_valid(workspace) or not workspace.visible or catalog_list == null or not catalog_list.is_visible_in_tree():
		if catalog_drag_index >= 0: _reset_catalog_drag()
		return
	if active_section not in ["변신","마법인형","성물","아이템"]:
		if catalog_drag_index >= 0: _reset_catalog_drag()
		return
	if event is InputEventScreenTouch:
		var touch: InputEventScreenTouch = event
		if touch.device == InputEvent.DEVICE_ID_EMULATION: return
		if touch.pressed and not touch.canceled and catalog_drag_index == -1:
			_begin_catalog_drag(touch.position,touch.index,false)
		elif touch.index == catalog_drag_touch and (not touch.pressed or touch.canceled):
			if not touch.canceled: _end_catalog_drag(touch.position)
			else: _reset_catalog_drag()
	elif event is InputEventScreenDrag and event.index == catalog_drag_touch and catalog_drag_index >= 0:
		_continue_catalog_drag(event.position)
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed and catalog_drag_index == -1:
			_begin_catalog_drag(event.position,-1,true)
		elif not event.pressed and catalog_drag_mouse: _end_catalog_drag(event.position)
	elif event is InputEventMouseMotion and catalog_drag_mouse and (event.button_mask & MOUSE_BUTTON_MASK_LEFT) != 0:
		_continue_catalog_drag(event.position)

func _set_catalog_detail_view(show_details: bool) -> void:
	catalog_details_active = show_details
	_fit_catalog_browser_layout()

func _fit_catalog_browser_layout() -> void:
	if is_instance_valid(relic_reference_view) and relic_reference_view.active:
		relic_reference_view.fit_layout()
		return
	if workspace == null or catalog_body_left == null or catalog_body_actions == null: return
	var compact: bool = workspace.content.size.x < 1040
	var short: bool = workspace.content.size.y < 430
	collection_status.visible = not short
	catalog_count.visible = not short
	catalog_preview.custom_minimum_size = Vector2(150 if compact else 180,0)
	catalog_list.fixed_icon_size = _catalog_icon_size()
	catalog_list.add_theme_constant_override("v_separation",10)
	catalog_search.custom_minimum_size.y = 34
	catalog_view_tabs.visible = (compact or CARD_RULES.CATEGORIES.has(active_section)) and active_section in ["아이템","변신","마법인형","성물"]
	catalog_grade_column.visible = not compact
	rarity_filter.visible = compact
	catalog_body_left.visible = not compact or not catalog_details_active
	catalog_body_actions.visible = not compact or catalog_details_active
	catalog_list.custom_minimum_size.x = 0
	catalog_list.max_columns = 4
	catalog_list.fixed_column_width = 116
	catalog_body_actions.size_flags_horizontal = Control.SIZE_EXPAND_FILL if compact else Control.SIZE_FILL
	catalog_body_actions.custom_minimum_size.x = 0 if compact else 520
	var actions_content: Control = catalog_body_actions.get_child(0)
	actions_content.custom_minimum_size.x = 0 if compact else 500
	catalog_list_tab.disabled = compact and not catalog_details_active
	catalog_details_tab.disabled = compact and catalog_details_active
	if is_instance_valid(companion_detail_view):companion_detail_view.fit_layout()

func _select_catalog_group_index(index: int) -> void:
	item_slot_filter = "all" if index == 0 else str(ITEM_SLOT_FILTERS[index - 1][0])
	item_grade_filter = "전체"
	catalog_grade_filter = "전체"
	rarity_filter.select(0)
	_refresh_catalog_list(catalog_search.text)

func _item_slot_label(slot_id: String) -> String:
	if slot_id == "all":
		return "전체"
	return super._item_slot_label(slot_id)

func _refresh_item_filter_controls() -> void:
	if rarity_filter != null:
		rarity_filter.select(maxi(0,["전체","일반","고급","희귀","영웅","전설","신화","유일"].find(item_grade_filter)))

func _refresh_catalog_list(filter_text: String) -> void:
	_filter_catalog_results(filter_text)
	catalog_page=0
	_apply_catalog_page()

func _filter_catalog_results(filter_text: String) -> void:
	ReferenceSurfaces.refresh_grade_counts(self)
	# The original paging, selection and native touch handler remain in use.
	catalog_filtered_results.clear()
	catalog_variant_counts.clear()
	if catalog_category == "아이템":
		for raw: Variant in catalog_data.get("아이템", []) as Array:
			if raw is Dictionary:
				var name_value: String = str((raw as Dictionary).get("name", ""))
				catalog_variant_counts[name_value] = int(catalog_variant_counts.get(name_value, 0)) + 1
	var query := filter_text.strip_edges().to_lower()
	for value: Variant in catalog_data.get(catalog_category,[]):
		if not value is Dictionary: continue
		var record: Dictionary = value
		# Original 523 items only (user rule 2026-12-08): legacy catalog rows
		# (Inven/game_db/TWILIGHT-made items) are never listed, so they can
		# be neither viewed nor picked; without the pack the list is empty.
		if catalog_category=="아이템" and (record.get("source_preserved_legacy_catalog",false) or record.get("source_m_native_item")!=true): continue
		if catalog_category=="아이템" and item_slot_filter!="all" and _item_filter_group(record)!=item_slot_filter: continue
		if catalog_grade_filter!="전체" and str(record.get("grade",""))!=catalog_grade_filter: continue
		if not query.is_empty():
			var searchable := "%s %s %s %s %s" % [record.get("name",""),record.get("grade",""),record.get("type",""),record.get("sourceId",""),record.get("desc","")]
			if not searchable.to_lower().contains(query): continue
		if catalog_category=="성물" and is_instance_valid(relic_reference_view) and not relic_reference_view.matches_type(record):continue
		catalog_filtered_results.append(record)
	if CARD_RULES.CATEGORIES.has(catalog_category):
		catalog_filtered_results.assign(CardOwnership.owned_first(catalog_filtered_results,card_collection_state.get("owned",{}).get(catalog_category,{})))

func _refresh_catalog_owned_order() -> void:
	var identity: String=CARD_RULES.card_id(selected_catalog_record)
	var scroll: float=catalog_list.get_v_scroll_bar().value
	var selected_index: int=-1
	_filter_catalog_results(catalog_search.text)
	for index: int in range(catalog_filtered_results.size()):
		if CARD_RULES.card_id(catalog_filtered_results[index])==identity:
			selected_index=index
			catalog_page=index/catalog_page_size
			break
	_apply_catalog_page()
	if selected_index>=0:_select_catalog_index(selected_index%catalog_page_size)
	catalog_list.get_v_scroll_bar().set_deferred("value",scroll)

func _catalog_initial_selection() -> int:
	if not _catalog_restore_id.is_empty():
		for index: int in range(catalog_results.size()):
			var record: Dictionary = catalog_results[index]
			if str(record.get("sourceId", record.get("name",""))) == _catalog_restore_id:
				return index
	return 0

func _apply_catalog_page() -> void:
	UI.clear_item_visual(catalog_preview)
	catalog_icon_generation += 1
	var request_id: int = catalog_icon_generation
	super._apply_catalog_page()
	# A fresh relic page starts at its first row; open_catalog restores saved views afterwards.
	if catalog_category=="성물":catalog_list.get_v_scroll_bar().value=0
	var source_card_images: Dictionary = {}
	var owned_cards: Dictionary = card_collection_state.get("owned",{}).get(catalog_category,{})
	for index: int in range(catalog_results.size()):
		var record: Dictionary = catalog_results[index]
		var grade_name := str(record.get("grade","일반"))
		var color: Color = UI.grade(grade_name)
		var item_label: String = str(record.get("name", ""))
		if catalog_category == "아이템" and _catalog_variant_count(item_label) > 1:
			item_label += "\nID " + str(record.get("sourceId", ""))
		catalog_list.set_item_text(index,item_label)
		catalog_list.set_item_custom_fg_color(index,color)
		catalog_list.set_item_custom_bg_color(index,Color(color,.08))
		if catalog_category == "아이템": catalog_list.set_item_icon(index,_catalog_icon_reserve())
		if catalog_category != "아이템":
			if SourceCardPresentation.native(record):
				var acquired: bool = owned_cards.get(CARD_RULES.card_id(record),false) == true
				var original: Dictionary = SourceCardPresentation.detail(record,acquired,false)
				catalog_list.set_item_icon(index,original.get("texture") as Texture2D)
				var evidence: Dictionary = original.duplicate(true)
				evidence.erase("texture")
				source_card_images[index] = evidence
			else:
				var path := str(record.get("image_path", ""))
				if path != "" and preload("res://scripts/resources/retired_assets.gd").usable(path):
					catalog_list.set_item_icon(index, load(path) as Texture2D)
		catalog_list.set_item_tooltip(index,"%s · %s%s" % [grade_name,record.get("name","")," · 원본 ID: %s" % record.get("sourceId","") if BUILD_FLAGS_UI.developer_ui() else ""])
	catalog_list.set_meta("source523_card_images",source_card_images)
	_refresh_option_awakening_markers()
	_refresh_option_awakening_entry()
	if catalog_results.is_empty():
		catalog_detail.text="검색 조건에 맞는 기록이 없습니다."
		catalog_equip_button.disabled=true
	(catalog_panel.find_child("ClearCatalog",true,false) as Button).visible=catalog_category!="아이템"
	if is_instance_valid(relic_reference_view):relic_reference_view.refresh_state(true)
	if is_instance_valid(catalog_card_chrome):catalog_card_chrome.refresh()
	if is_instance_valid(companion_detail_view):companion_detail_view.refresh()
	SourceCardPresentation.apply(self)
	# Render the original source-ID icons in small batches so all item names
	# appear immediately instead of the browser blocking during 40 image effects.
	if catalog_category == "아이템": catalog_list.fixed_icon_size = _catalog_icon_size()
	call_deferred("_fill_catalog_page_icons", request_id)

## Same-size original icon cells of the item catalog list. Card catalogs keep
## their portrait art size.
const CATALOG_ITEM_ICON := Vector2i(64,64)
const CATALOG_ITEM_ICON_SHORT := Vector2i(52,52)
var catalog_icon_layer: Control
var catalog_icon_views: Array[TextureRect] = []
var _catalog_icon_slot: PlaceholderTexture2D

func _catalog_icon_size() -> Vector2i:
	var short: bool = workspace != null and workspace.content.size.y < 430
	if catalog_category == "아이템": return CATALOG_ITEM_ICON_SHORT if short else CATALOG_ITEM_ICON
	return Vector2i(78,92) if short else Vector2i(94,116)

## An empty, same-size icon slot for every item row: the list keeps one cell
## size whether or not the row's picture is a texture or an animated scene.
func _catalog_icon_reserve() -> Texture2D:
	var wanted: Vector2 = Vector2(_catalog_icon_size())
	if _catalog_icon_slot == null: _catalog_icon_slot = PlaceholderTexture2D.new()
	_catalog_icon_slot.size = wanted
	return _catalog_icon_slot

func _fill_catalog_page_icons(request_id: int) -> void:
	if catalog_list == null or request_id != catalog_icon_generation: return
	catalog_list.fixed_icon_size = _catalog_icon_size()
	var item_page: bool = catalog_category == "아이템"
	for index: int in range(catalog_icon_views.size()):
		if index >= catalog_results.size() or not item_page:
			UI.clear_item_visual(catalog_icon_views[index])
			catalog_icon_views[index].hide()
	if not item_page or not is_instance_valid(catalog_icon_layer): return
	for index: int in range(mini(catalog_results.size(), catalog_list.item_count)):
		catalog_list.set_item_icon(index, _catalog_icon_reserve())
	_layout_catalog_icon_views()
	for index: int in range(catalog_results.size()):
		if request_id != catalog_icon_generation or catalog_category != "아이템":
			return
		if index >= catalog_list.item_count: break
		var record: Dictionary = catalog_results[index]
		var view: TextureRect = _catalog_icon_view(index)
		UI.apply_item_visual(view, record, str(record.get("name", "")), item_image_index.get("아이템", {}), "slot")
		view.show()
		if index % 4 == 3:
			await get_tree().process_frame
	_layout_catalog_icon_views()

func _catalog_icon_view(index: int) -> TextureRect:
	while catalog_icon_views.size() <= index:
		var view := TextureRect.new()
		view.name = "CatalogItemIcon%d" % catalog_icon_views.size()
		view.mouse_filter = Control.MOUSE_FILTER_IGNORE
		view.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		view.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		view.hide()
		catalog_icon_layer.add_child(view)
		catalog_icon_views.append(view)
	return catalog_icon_views[index]

## Puts each icon cell over its row's reserved icon slot (ItemList top-icon
## layout: centered, icon_margin below the cell top, minus the scroll).
func _layout_catalog_icon_views() -> void:
	if catalog_list == null or not is_instance_valid(catalog_icon_layer): return
	if catalog_category != "아이템":
		for view: TextureRect in catalog_icon_views: view.hide()
		return
	catalog_list.force_update_list_size()
	var icon: Vector2 = Vector2(catalog_list.fixed_icon_size)
	var margin: float = float(catalog_list.get_theme_constant("icon_margin"))
	var scroll: float = catalog_list.get_v_scroll_bar().value
	for index: int in range(catalog_icon_views.size()):
		var view: TextureRect = catalog_icon_views[index]
		if index >= catalog_list.item_count or index >= catalog_results.size():
			view.hide()
			continue
		var cell: Rect2 = catalog_list.get_item_rect(index)
		view.position = Vector2(cell.position.x + floorf((cell.size.x - icon.x) * 0.5), cell.position.y + margin - scroll)
		view.size = icon

func _request_playtest_catalog_grant(amount: int = 1) -> void:
	if not catalog_grant_tools_visible() or catalog_category != "아이템" or selected_catalog_record.is_empty():
		return
	var source_id: String = str(selected_catalog_record.get("sourceId", ""))
	if source_id != "":
		playtest_catalog_variant_grant_requested.emit(source_id, amount)
	else:
		playtest_catalog_grant_requested.emit(str(selected_catalog_record.get("name", "")), amount)

func _request_playtest_aden() -> void:
	if catalog_grant_tools_visible(): playtest_aden_grant_requested.emit()

func _catalog_variant_count(item_name: String) -> int:
	return int(catalog_variant_counts.get(item_name, 0))

func _catalog_pinned_instance_id(record: Dictionary) -> String:
	var source_id: String = str(record.get("sourceId", ""))
	var name_value: String = str(record.get("name", ""))
	var state: Variant = character_state.get("item_instances", {})
	if not (state is Dictionary):
		return ""
	for raw_id: Variant in (state as Dictionary).keys():
		var raw_entry: Variant = (state as Dictionary)[raw_id]
		if not (raw_entry is Dictionary):
			continue
		var entry: Dictionary = raw_entry as Dictionary
		if str(entry.get("name", "")) != name_value:
			continue
		if str(entry.get("sourceId", "")) == source_id:
			return str(raw_id)
		var pinned: Variant = entry.get("record", {})
		if pinned is Dictionary and str((pinned as Dictionary).get("sourceId", "")) == source_id:
			return str(raw_id)
	return ""

func _on_catalog_item_selected(index: int) -> void:
	UI.clear_item_visual(catalog_preview)
	super._on_catalog_item_selected(index)
	catalog_quickslot_button.disabled = catalog_category != "아이템" or selected_catalog_record.is_empty() \
		or get_parent()._quickslot_catalog_key(selected_catalog_record).is_empty()
	if selected_catalog_record.is_empty():
		if playtest_grant_button != null: playtest_grant_button.disabled = true
		if playtest_grant_bulk_button != null: playtest_grant_bulk_button.disabled = true
		_refresh_option_awakening_entry()
		return
	if playtest_grant_button != null:
		playtest_grant_button.disabled = catalog_category != "아이템"
	if playtest_grant_bulk_button != null:
		# The world keeps equipment at the usual small grant (its own limit).
		playtest_grant_bulk_button.disabled = catalog_category != "아이템"
	var item_name := str(selected_catalog_record.get("name",""))
	var grade_name := str(selected_catalog_record.get("grade","일반"))
	var option_lines := PackedStringArray()
	var option_record: Dictionary = selected_catalog_record
	if catalog_category in ["변신","마법인형","성물"] and option_record.get("source_snapshot")=="patch523":
		var current: Dictionary=preload("res://scripts/lineagem_base508.gd").canonical(option_record)
		if not current.is_empty():option_record=current
	var shown_options: Variant=option_record.get("source_card_display_options")
	if shown_options is Array:
		for row: Dictionary in shown_options:
			option_lines.append("• "+UI.safe((str(row.label)+" "+str(row.value)).strip_edges()))
	else:
		for value: Variant in option_record.get("sourceOptions",[]):
			var option: String = str(value).replace("PVP","PVE").replace("PvP","PvE")
			if option.contains("손상") or option.contains("저주"): continue
			option_lines.append("• "+UI.safe(option)+CARD_OPTION_VISIBILITY.suffix(catalog_category,option,option_record))
	catalog_detail.text = "[font_size=18][b][color=#%s]%s[/color][/b][/font_size]\n%s\n\n%s" % [GRADE_COLORS.color(selected_catalog_record, UI.TEXT).to_html(false),UI.safe(item_name),UI.safe(selected_catalog_record.get("type","")),"\n".join(option_lines) if not option_lines.is_empty() else UI.safe(selected_catalog_record.get("desc",""))]
	if catalog_category == "아이템":
		UI.apply_item_visual(catalog_preview,selected_catalog_record,item_name,item_image_index.get("아이템",{}),"detail")
	catalog_detail.text="[color=#%s]%s[/color]\n%s" % [UI.grade(grade_name).to_html(false),UI.safe(grade_name),catalog_detail.text]
	if catalog_category=="아이템":
		var owned := int(lineage_inventory_ui.inventory.get(item_name,0)) if lineage_inventory_ui!=null else 0
		catalog_detail.text+="\n보유 수량: %d" % owned
		var native_details: String = preload("res://scripts/cards/mystery_card523.gd").described(preload("res://scripts/loot/patch523_monster_drops.gd").item_details(selected_catalog_record) + preload("res://scripts/loot/box_original_chance523.gd").text(selected_catalog_record), selected_catalog_record)
		if not native_details.is_empty(): catalog_detail.text += "\n\n" + UI.safe(native_details)
		var developer: bool = developer_tools_visible()
		if developer: catalog_detail.text += "\n\n" + UI.safe(preload("res://scripts/loot/patch523_monster_drops.gd").source_text(selected_catalog_record))
		match str(selected_catalog_record.get("grade_evidence","")) if developer else "":
			"inven_item_quality":
				catalog_detail.text+="\n등급 판정: 원본 아이템 DB 등급 확인"
			"inven_original_artwork_filename":
				catalog_detail.text+="\n등급 판정: 원본 이미지 파일명 기반 (검증 필요)"
			"inven_item_quality_unmapped":
				catalog_detail.text+="\n등급 판정: 원본 특수 분류 · 표준 등급 미확인"
		var variants: int = _catalog_variant_count(item_name)
		var pinned_id: String = _catalog_pinned_instance_id(selected_catalog_record) if variants > 1 else ""
		if variants > 1 and developer:
			catalog_detail.text+="\n동일 이름 %d종 · 원본 ID %s · 다른 ID와 구별" % [variants,selected_catalog_record.get("sourceId","")]
			if owned > 0 and pinned_id.is_empty():
				catalog_detail.text+="\n이 원본 ID로 지급한 장비 없음 · 이름만 같은 장비를 대신 장착하지 않습니다"
		catalog_equip_button.text="보유 아이템 장착 / 사용" if owned>0 else "미보유 · 조회 전용"
		catalog_equip_button.disabled=owned<=0 or (variants>1 and pinned_id.is_empty())
	else:
		var equipped: Dictionary = character_state.get("equipped",{}).get(catalog_category,{})
		var applied := str(equipped.get("name",""))==item_name
		catalog_equip_button.text="현재 적용 중" if applied else {"변신":"변신","마법인형":"소환","성물":"성물 적용"}.get(catalog_category,"적용")
		catalog_equip_button.disabled=applied
		catalog_detail.text += "\n\n현재 적용: "+UI.safe(equipped.get("name","없음"))
		var unlocks: Dictionary = card_collection_state.get("owned", {}) as Dictionary
		var category_unlocks: Dictionary = unlocks.get(catalog_category, {}) as Dictionary
		var extras: Dictionary = card_collection_state.get("spare", {}) as Dictionary
		var category_extras: Dictionary = extras.get(catalog_category, {}) as Dictionary
		var identity: String = CARD_RULES.card_id(selected_catalog_record)
		var duplicates: int = maxi(0, int(category_extras.get(identity, 0)))
		var copies: int = (1 if category_unlocks.has(identity) else 0) + duplicates
		catalog_detail.text += "\n카드 보유: %d장 · 합성/각성 재료: 중복 %d장" % [copies, duplicates]
		if copies > 0: catalog_detail.text += "\n첫 획득 1장은 영구 보유하며 소모되지 않습니다."
		var awakening: Dictionary = get_parent().option_awakening.card_options(catalog_category,identity)
		if not awakening.is_empty():
			var awakened: bool = awakening.awakened
			var effects: Array = awakening.applied if awakened else awakening.preview
			if not effects.is_empty():
				catalog_detail.text += "\n\n"+ ("각성 적용 효과" if awakened else "각성 시 추가 능력")
				for effect: String in effects:catalog_detail.text += "\n• "+UI.safe(effect)
	_refresh_option_awakening_entry()
	if is_instance_valid(relic_reference_view):relic_reference_view.refresh_state()
	if is_instance_valid(catalog_card_chrome):catalog_card_chrome.refresh()
	if is_instance_valid(companion_detail_view):companion_detail_view.refresh()
	SourceCardPresentation.apply(self)

func _equip_selected_catalog() -> void:
	if selected_catalog_record.is_empty(): return
	if catalog_category=="아이템":
		var item_name := str(selected_catalog_record.get("name",""))
		if int(lineage_inventory_ui.inventory.get(item_name,0))>0:
			var variants: int = _catalog_variant_count(item_name)
			if variants > 1:
				var pinned_id: String = _catalog_pinned_instance_id(selected_catalog_record)
				if pinned_id != "":
					inventory_item_activated.emit(item_name + "@@@" + pinned_id)
			else:
				inventory_item_activated.emit(item_name)
	else:
		var category: String = catalog_category
		var record: Dictionary = selected_catalog_record.duplicate(true)
		FixedReview.request(self,{"변신":"변신 확인","마법인형":"소환 확인","성물":"성물 적용"}.get(category,"적용 확인"),str(record.get("name",""))+"을(를) 적용하시겠습니까?","적용",func(_count: int) -> void:
			catalog_equip_requested.emit(category,record)
			if catalog_category == category and selected_catalog_record == record:
				if SourceCardPresentation.native(record):SourceCardPresentation.apply(self)
				else:
					catalog_equip_button.text="현재 적용 중"
					catalog_equip_button.disabled=true)

## The current Land's original World (the single authored offer) is shown
## right away instead of waiting for its row button; same select call.
## The window is shown first; its World's picture (decoded by a worker) and the
## player's spot in the middle follow a few frames later.
func _select_current_world_map() -> void:
	var offered: Variant=original_main_ui_status.get("world_map",{}).get("offered_world_id")
	var view: Variant=original_main_ui_controller.get("_world_map")
	var opened: Variant=view.get("_scene") if is_instance_valid(view) else null
	if typeof(offered)==TYPE_INT and int(offered)>0 and is_instance_valid(opened):
		var shown: WeakRef=weakref(opened)
		var ready:=func() -> void:
			if shown.get_ref()!=null and original_main_ui_controller.world_map_is_open() and original_main_ui_controller.get("_world_map").get("_scene")==shown.get_ref():_apply_current_world_map()
		if preload("res://scripts/maps/current523_map_images.gd").prepare_window(int(offered),ready):
			original_main_ui_status["world_map_selection"]={"ok":false,"pending":true,"selected_world_id":int(offered)}
			return
	_apply_current_world_map()

func _apply_current_world_map() -> void:
	var opened: Dictionary=original_main_ui_status.get("world_map",{})
	var offered: Variant=opened.get("offered_world_id")
	var view: Variant=original_main_ui_controller.get("_world_map")
	if typeof(offered)!=TYPE_INT or int(offered)<=0 or not is_instance_valid(view) or not view.has_method("select_offered_world"):return
	var cell: Variant=null
	var world_node: Node=get_parent()
	if is_instance_valid(world_node) and world_node.get("field_map")!=null and world_node.field_map.get("coordinates")!=null and is_instance_valid(world_node.get("player")):
		var source: Vector2=world_node.field_map.coordinates.to_source(world_node.player.global_position)
		if source.is_finite():cell=Vector2i(floori(source.x),floori(source.y))
	var selected: Dictionary=view.call("select_offered_world",int(offered),cell)
	# Keep only the outcome: the full result carries the map texture, which
	# must be released when the window closes (phone memory).
	original_main_ui_status["world_map_selection"]={"ok":selected.get("ok",false),"image_applied":selected.get("image_applied",false),"selected_world_id":selected.get("selected_world_id",0),"reason":str(selected.get("error",selected.get("unresolved_field","")))}
	if original_main_ui_status.world_map_selection.get("image_applied",false) and is_instance_valid(world_node) and world_node.get("field_map")!=null:
		original_main_ui_status["world_map_centered"]=_center_world_map(view,int(offered),world_node)

## Scrolls the original map so the player's spot is in the middle, through the
## same image_pixel_at / scroll_geometry / set_scroll_position calls the drag
## input uses. The pixel target uses the OWN UIMapImageInfo registration.
func _center_world_map(view: Object, world_id: int, world_node: Node) -> Dictionary:
	var target: Vector2=preload("res://scripts/maps/current523_map_images.gd").image_pixel(world_node.field_map.get("coordinates"),world_id,world_node.player.global_position)
	var geometry: Dictionary=view.call("scroll_geometry")
	if not target.is_finite() or not geometry.get("ok",false):return {"ok":false,"reason":"world_map_center_unavailable"}
	var transform: Transform2D=geometry.input_to_viewport
	if not is_finite(transform.determinant()) or is_zero_approx(transform.determinant()):return {"ok":false,"reason":"world_map_scroll_transform_invalid"}
	var middle: Vector2=transform*(Vector2(geometry.viewport_extent)*0.5)
	var here: Dictionary=view.call("image_pixel_at",middle)
	var right: Dictionary=view.call("image_pixel_at",middle+Vector2(8,0))
	var down: Dictionary=view.call("image_pixel_at",middle+Vector2(0,8))
	if not here.get("ok",false) or not right.get("ok",false) or not down.get("ok",false):return {"ok":false,"reason":"world_map_center_pixel_unavailable"}
	# Pixels per viewport unit around the middle, then the viewport move that
	# brings the target pixel to the middle.
	var jacobian:=Transform2D((Vector2(right.raw_pixel)-Vector2(here.raw_pixel))/8.0,(Vector2(down.raw_pixel)-Vector2(here.raw_pixel))/8.0,Vector2.ZERO)
	if is_zero_approx(jacobian.determinant()):return {"ok":false,"reason":"world_map_image_scale_invalid"}
	var move: Vector2=jacobian.affine_inverse().basis_xform(target-Vector2(here.raw_pixel))
	var local: Vector2=transform.affine_inverse().basis_xform(-move)
	return view.call("set_scroll_position",Vector2(geometry.content_position)+Vector2(local.x,-local.y))

## 사용자 목록 11: the minimap's tap opens the original world map (false: no
## original map is connected, the minimap keeps its walk). An open map stays open.
func open_world_map_from_minimap() -> bool:
	if not is_instance_valid(original_main_ui_controller) or not original_main_ui_controller.has_world_map_binding():return false
	if not original_main_ui_controller.world_map_is_open():toggle_map()
	return true

## Map_All 내 위치 보기: the open map scrolls back to the player's spot.
func center_world_map_on_player() -> Dictionary:
	if not is_instance_valid(original_main_ui_controller) or not original_main_ui_controller.world_map_is_open():return {"ok":false,"reason":"world_map_not_open"}
	var offered: Variant=original_main_ui_status.get("world_map",{}).get("offered_world_id")
	var view: Variant=original_main_ui_controller.get("_world_map")
	var world_node: Node=get_parent()
	if typeof(offered)!=TYPE_INT or not is_instance_valid(view) or not is_instance_valid(world_node) or world_node.get("field_map")==null:return {"ok":false,"reason":"world_map_center_unavailable"}
	return _center_world_map(view,int(offered),world_node)

func toggle_map() -> void:
	if is_instance_valid(original_main_ui_controller) and original_main_ui_controller.has_world_map_binding():
		if not original_main_ui_controller.world_map_is_open():_close_workspace()
		original_main_ui_status["world_map"]=original_main_ui_controller.toggle_world_map()
		if not original_main_ui_status.world_map.get("ok",false):show_message("원본 지도 데이터를 사용할 수 없습니다.")
		elif original_main_ui_controller.world_map_is_open():_select_current_world_map()
		return
	if active_section=="map" and workspace.visible:
		_close_workspace()
		return
	_open_window("map","월드맵","지역을 선택하면 기존 이동 기능으로 해당 지역에 진입합니다.")
	var col: VBoxContainer=workspace.column()
	col.add_child(UI.label("WORLD OF ADEN",20,UI.GOLD))
	col.add_child(UI.button("포탈·출현 정보", func() -> void: preload("res://scripts/ui/patch523_world_panel.gd").open(self), Vector2(180,36)))
	col.get_child(col.get_child_count()-1).name = "OpenWorldLinks"
	var row := HBoxContainer.new()
	row.size_flags_vertical=Control.SIZE_EXPAND_FILL
	col.add_child(row)
	var regions := VBoxContainer.new()
	regions.custom_minimum_size.x=270
	row.add_child(regions)
	var region_count: Label = UI.label("지역 선택  ·  %d개 지역" % map_records.size(),15)
	region_count.name = "RegionCount"
	regions.add_child(region_count)
	region_selection=preload("res://scripts/ui/native_touch_list.gd").new()
	region_selection.name="RegionSelection"
	region_selection.size_flags_vertical=Control.SIZE_EXPAND_FILL
	regions.add_child(region_selection)
	for record: Dictionary in map_records:
		var index: int = region_selection.add_item(str(record.get("name",record.get("id",""))))
		region_selection.set_item_metadata(index,str(record.id))
	_add_original_map_controls(regions)
	var enter := preload("res://scripts/ui/native_touch_button.gd").new()
	enter.text = "선택 지역으로 이동"
	enter.custom_minimum_size.y = 44
	enter.pressed.connect(func() -> void:
		var indices: PackedInt32Array=region_selection.get_selected_items()
		if not indices.is_empty(): map_selected.emit(str(region_selection.get_item_metadata(indices[0]))))
	enter.name="EnterRegion"
	regions.add_child(enter)
	for index: int in range(map_records.size()):
		if str(map_records[index].get("id",""))==str(get_parent().active_map_id): region_selection.select(index)
	if region_selection.get_selected_items().is_empty() and region_selection.item_count>0: region_selection.select(0)
	var map_view = _window_script("res://scripts/ui/renewal_map.gd").new()
	map_view.name="RegionMap"
	map_view.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	row.add_child(map_view)
	map_view.configure(get_parent(),get_parent().field_map)
	col.add_child(UI.label("금색: NPC · 청록: 이동석 · 붉은색: 몬스터 · 십자: 내 위치",12,UI.MUTED))

func refresh_maps(value: Array) -> void:
	map_records=value.duplicate(true)
	super.refresh_maps(value)

## The original 523 skill window (Skill_All, source_main_skill_window) first;
## the existing skills window otherwise and for a skill's details.
func open_skills() -> void:
	_open_window("skills","스킬","")
	var native: Dictionary={"ok":false,"code":"source_skill_window_controller_unavailable"}
	if is_instance_valid(original_main_ui_controller) and original_main_ui_controller.has_method("try_open_skill_window"):
		native=original_main_ui_controller.try_open_skill_window()
	original_main_ui_status["skill_window"]=native
	if native.get("handled",false):
		if pointer_transfer!=null:pointer_transfer.cancel()
		workspace.hide()
		_sync_screen_focus()
		return
	if _hold_original_inventory_window("스킬",native):return
	if is_instance_valid(original_main_ui_controller):_report_original_fallback("스킬",native)
	open_skills_workspace()

func open_skills_workspace(focus: String="") -> void:
	_open_window("skills","스킬" if focus.is_empty() else "스킬 상세","")
	skills_view=_window_script("res://scripts/ui/renewal_skills.gd").new()
	workspace.mount(skills_view)
	skills_view.configure(self,focus)
	if not focus.is_empty():workspace.set_back_available(true)

## Original tutorial (Tutorial_Scene_65 / 74 / 81 / 84): "아이템이나 스킬을
## 선택한 상태에서 비어있는 퀵 슬롯을 터치하면, 바로 사용할 수 있도록 퀵 슬롯
## 지정 됩니다." Only while the open skill window or bag shows the tapped
## name, so a stray tap on a vacant slot in a fight registers nothing.
func _named_quickslot_choice() -> Dictionary:
	if is_instance_valid(original_main_ui_controller) and original_main_ui_controller.has_method("skill_window"):
		var window: RefCounted = original_main_ui_controller.skill_window()
		if window != null and window.is_open() and not window.detail_is_open():
			var skill: String = str(window.name_shown)
			return {} if skill.is_empty() or skill != str(window.selected()) else {"kind":"skill","id":skill,"disarm":Callable(window,"_hide_name")}
	var bag: Variant = lineage_inventory_ui
	if not is_instance_valid(bag) or not bag.has_method("item_name_is_shown") or not (original_inventory_is_open() or bag.is_visible_in_tree() and bag.inventory_panel.is_visible_in_tree()): return {}
	return {"kind":"item","id":str(bag.selected_item),"disarm":Callable(bag,"disarm_item_action")} if bag.item_name_is_shown() else {}

func _register_named_on_empty_quickslot(slot_index: int) -> bool:
	var world: Node = get_parent()
	if not world is Object or slot_index < 0 or slot_index >= world.quickslots.size() or not (world.quickslots[slot_index] as Dictionary).is_empty(): return false
	var choice: Dictionary = _named_quickslot_choice()
	if choice.is_empty(): return false
	var reason: String = world._quickslot_registration_error(str(choice.kind),str(choice.id))
	if reason.is_empty():
		quickslot_assignment_requested.emit(slot_index,str(choice.kind),str(choice.id))
		# One name, one slot: the next vacant slot needs a new tap.
		(choice.disarm as Callable).call()
	else: show_message(reason)
	return true

## A vacant HUD slot is the player-facing entry point, even while the
## item catalogue (and its grant controls) stays retired.
func open_quickslot_item_search(slot_index: int) -> bool:
	if _register_named_on_empty_quickslot(slot_index): return true
	if class_picker_initial or not active_section.is_empty() or workspace.visible or original_inventory_is_open():
		return false
	var world: Node = get_parent()
	if slot_index < 0 or slot_index >= world.quickslots.size() or not (world.quickslots[slot_index] as Dictionary).is_empty():
		return false
	_open_window("quickbind", "퀵슬롯 아이템 등록", "")
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	workspace.mount(scroll)
	var picker: Control = _window_script("res://scripts/ui/quickslot_item_search.gd").new()
	picker.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(picker)
	picker.configure(world, slot_index, _emit_quickslot_assignment)
	workspace.fit_viewport()
	return true

func _register_catalog_quickslot() -> void:
	if catalog_category != "아이템" or selected_catalog_record.is_empty(): return
	var key: String = get_parent()._quickslot_catalog_key(selected_catalog_record)
	if not key.is_empty():
		_open_quickslot_picker("catalog_item", key, str(selected_catalog_record.get("name", "")))

func _open_quickslot_picker(entry_kind: String,entry_id: String,display_name: String) -> void:
	var reason: String = get_parent()._quickslot_registration_error(entry_kind,entry_id)
	if not reason.is_empty(): show_message(reason); return
	_open_window("quickbind","퀵슬롯 등록","")
	pending_quickslot_binding = {"kind":entry_kind,"id":entry_id}
	# The window stays above the bottom quick slots (RenewalWindow
	# _keep_above_quickslots); on a short screen its list scrolls instead.
	var scroll := ScrollContainer.new()
	scroll.name = "QuickslotPickerScroll"
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.add_theme_stylebox_override("panel",StyleBoxEmpty.new())
	workspace.mount(scroll)
	var column := VBoxContainer.new()
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(column)
	column.add_child(UI.section(display_name,17))
	column.add_child(UI.section("하단 퀵슬롯 또는 아래 위치를 누르세요.\n페이지 버튼으로 등록할 페이지를 바꿀 수 있습니다.",13))
	quickslot_picker_hint = UI.label("",12,UI.GOLD)
	column.add_child(quickslot_picker_hint)
	var grid := GridContainer.new()
	grid.columns = 2
	column.add_child(grid)
	for slot: int in range(5):
		for group: int in range(2):
			var visible_index: int = group*5+slot
			var button := UI.button(("왼쪽" if group == 0 else "오른쪽")+" %d" % (slot+1),func() -> void:
				_emit_quickslot_assignment(quickslot_index(visible_index),entry_kind,entry_id),Vector2(162,40))
			grid.add_child(button)
			workspace.register_scroll_drag(scroll,button)
	var cancel: Button = UI.button("취소",_close_workspace)
	column.add_child(cancel)
	workspace.register_scroll_drag(scroll,cancel)
	_render_quickslots(lineage_inventory_ui.inventory,{})
	workspace.fit_viewport()

## Viewport y of the top edge of the bottom quick slots (both pages, the
## original or the TWILIGHT ones), INF when none is shown.
func quickslot_band_top() -> float:
	var top: float = INF
	if is_instance_valid(original_main_ui_controller) and original_main_ui_controller.has_method("quickslot_band_rect"):
		var band: Rect2 = original_main_ui_controller.quickslot_band_rect()
		if band.has_area(): top = band.position.y
	for button: Button in v20_quickslot_buttons:
		if is_instance_valid(button) and button.is_visible_in_tree():
			top = minf(top,button.get_global_transform_with_canvas().origin.y)
	return top

func _emit_quickslot_assignment(slot_index: int,entry_kind: String,entry_id: String) -> void:
	var reason: String = get_parent()._quickslot_registration_error(entry_kind,entry_id)
	if not reason.is_empty(): show_message(reason); return
	quickslot_assignment_requested.emit(slot_index,entry_kind,entry_id)
	_close_workspace()

func _open_enhance_chooser() -> void:
	_open_window("enhance","장비 강화","기존 인벤토리 주문서 · 실제 게임 강화 확률")
	if _open_original_enchant("",[]): return
	if _hold_original_inventory_window("장비 강화",original_main_ui_status.get("enchant_window",original_main_ui_bind_problem)):return
	var forge = _window_script("res://scripts/ui/renewal_forge.gd").new()
	workspace.mount(forge)
	forge.configure_scrolls(self)

func open_bag_item_enhancement(reference: String) -> Dictionary:
	if not is_instance_valid(original_main_ui_controller):
		return {"ok":false,"handled":false,"code":"source_bag_enchant_unavailable"}
	_open_window("enhance","장비 강화","")
	var native: Dictionary = original_main_ui_controller.try_open_bag_item_enhancement(reference)
	original_main_ui_status["enchant_window"] = native
	if native.get("handled",false):
		if pointer_transfer != null: pointer_transfer.cancel()
		workspace.hide()
		_sync_screen_focus()
	else:
		_close_workspace()
		show_message("원본 장비 강화 화면을 열 수 없습니다.")
	return native

func is_enhancement_presenting() -> bool:
	if is_instance_valid(enhancement_reveal) and not enhancement_reveal.is_queued_for_deletion(): return true
	var window: Variant = _original_enchant_window()
	return window != null and bool(window.call("is_presenting"))

## The open original 523 Enchant window (source_main_enchant_window), or null.
func _original_enchant_window() -> Variant:
	if not is_instance_valid(original_main_ui_controller) or not original_main_ui_controller.has_method("enchant_window_is_open") or not original_main_ui_controller.enchant_window_is_open(): return null
	var window: Variant = original_main_ui_controller.enchant_window()
	return window if window != null and window.has_method("present_result") else null

## A guaranteed 안전 구간 success: no result screen, but the original window
## still plays its Fx_Enchant_Start streak (주문서 -> 대상) for the roll.
func play_enhancement_beam() -> bool:
	if is_enhancement_presenting(): return false
	var window: Variant = _original_enchant_window()
	return window != null and window.has_method("play_beam") and bool(window.call("play_beam"))

## A roll below its group's result-screen level: the streak, then the original
## window's own short banner with `message`. False without that window.
func show_enhancement_banner(result_type: String, from_level: int, to_level: int, message: String, banner: String = "") -> bool:
	if is_enhancement_presenting(): return false
	var window: Variant = _original_enchant_window()
	return window != null and window.has_method("present_banner") and bool(window.call("present_banner",result_type,from_level,to_level,message,banner))

## A committed 축복 부여 on the original window (streak, 강화 결과 screen).
## False without that window: the caller tells it in words.
func show_blessing_result(success: bool, effect: String) -> bool:
	if is_enhancement_presenting(): return false
	var window: Variant = _original_enchant_window()
	return window != null and window.has_method("present_blessing") and bool(window.call("present_blessing",success,effect))

func show_enhancement_result(result_type: String, item_name: String, from_level: int, to_level: int, powder: int = 0) -> void:
	# The authoritative transaction has already rolled. This screen only presents it.
	if is_enhancement_presenting(): return
	# 소실 pays 축복의 가루 (BlessPowderAmount); the committed amount is shown
	# with the result instead of only the combat log.
	var powder_text: String = "축복의 가루 %s개 획득" % preload("res://scripts/ui/korean_amount.gd").full(powder) if powder > 0 else ""
	# Over the original window the client's own in-window presentation plays
	# (Fx_Enchant_Start + Enchant_Popup_Message); no full-screen layer covers
	# the window, so its texts never mix with result texts.
	var window: Variant = _original_enchant_window()
	if window != null:
		if window.has_method("set_result_reward"): window.call("set_result_reward", {"label":"축복의 가루","amount":powder} if powder > 0 else {})
		if bool(window.call("present_result",result_type,from_level,to_level)):
			if not powder_text.is_empty(): after_enhancement_reveal(show_message.bind(powder_text))
			return
	if requires_original_inventory_ui():
		var result: String=str({"success":"강화 성공","decrease":"강화 하락","destroy":"장비 소실","maintain":"강화 유지"}.get(result_type,"강화 결과"))
		show_message("%s · %s%s%s" % [result,item_name," +%d → +%d" % [from_level,to_level] if result_type != "destroy" else ""," · "+powder_text if not powder_text.is_empty() else ""])
		return
	if not powder_text.is_empty(): show_message(powder_text)
	var layer := CanvasLayer.new()
	layer.name = "EnhancementRevealLayer"
	layer.layer = 110
	add_child(layer)
	var stage: Control = EnhancementReveal.new()
	var settings: Dictionary = get_parent().presentation_settings
	stage.reduced_motion = bool(settings.get("reduced_motion",false))
	stage.intensity = clampf(float(settings.get("impact_intensity",0.85)),0.0,1.5)
	stage.low_detail = str(settings.get("effect_detail","full")) == "low"
	enhancement_reveal = stage
	layer.add_child(stage)
	var record: Dictionary = get_parent()._find_catalog_item_record(item_name)
	stage.present(result_type,item_name,from_level,to_level,UI.item_icon(record,item_name,item_image_index.get("아이템",{})))
	stage.finished.connect(func() -> void:
		enhancement_reveal = null
		layer.queue_free())

func open_blessing_targets(scroll_name: String, candidates: Array) -> void:
	_open_window("enhance", "장비 축복 부여", scroll_name + " · 장비 개체별 축복")
	if _open_original_enchant(scroll_name,candidates,true):return
	if _hold_original_inventory_window("축복 부여",original_main_ui_status.get("enchant_window",original_main_ui_bind_problem)):return
	var forge = _window_script("res://scripts/ui/renewal_forge.gd").new()
	workspace.mount(forge)
	forge.configure_blessing(self, scroll_name, candidates)
	enhancement_forge=forge

var enhancement_forge: Control

## The original 523 EnchantScene over the authoritative target candidates.
func _open_original_enchant(scroll_name: String, candidates: Array, blessing: bool=false) -> bool:
	if not is_instance_valid(original_main_ui_controller) or not original_main_ui_controller.has_method("try_open_enchant_window"): return false
	var native: Dictionary = original_main_ui_controller.try_open_enchant_window(scroll_name,candidates,blessing)
	original_main_ui_status["enchant_window"] = native
	if native.get("handled",false):
		if pointer_transfer != null: pointer_transfer.cancel()
		workspace.hide()
		_sync_screen_focus()
		return true
	return false

func open_enhancement(scroll_name: String, candidates: Array) -> void:
	_open_enhancement(scroll_name,candidates,false)

func open_original_enhancement(scroll_name: String, candidates: Array) -> bool:
	return _open_enhancement(scroll_name,candidates,true)

func _open_enhancement(scroll_name: String, candidates: Array, original_only: bool) -> bool:
	if active_section == "enhance" and is_instance_valid(original_main_ui_controller) and original_main_ui_controller.has_method("enchant_window_is_open") and original_main_ui_controller.enchant_window_is_open():
		enhancement_scroll_name = scroll_name
		enhancement_candidates = candidates.duplicate(true)
		if _open_original_enchant(scroll_name,candidates): return true
	# Same scroll, window still open (the usual "강화 → 결과 → 다시 강화"
	# loop): update the rows in place instead of rebuilding the whole window.
	if not original_only and active_section == "enhance" and is_instance_valid(enhancement_forge) and enhancement_forge.is_inside_tree() \
			and str(enhancement_forge.get("mode")) == "target" and enhancement_scroll_name == scroll_name:
		enhancement_candidates = candidates.duplicate(true)
		enhancement_forge.call("refresh_targets", candidates)
		_bind_original_enhance_action(enhancement_forge)
		return true
	enhancement_scroll_name = scroll_name
	enhancement_candidates = candidates.duplicate(true)
	_open_window("enhance","장비 강화",scroll_name+" · 실제 게임 강화 확률")
	if _open_original_enchant(scroll_name,candidates): return true
	if _hold_original_inventory_window("장비 강화",original_main_ui_status.get("enchant_window",original_main_ui_bind_problem)):return false
	if original_only:return false
	var forge = _window_script("res://scripts/ui/renewal_forge.gd").new()
	workspace.mount(forge)
	forge.configure_targets(self,scroll_name,candidates)
	enhancement_forge = forge
	_bind_original_enhance_action(forge)
	return true

func _bind_original_enhance_action(forge: Control) -> void:
	if is_instance_valid(original_main_ui_controller):original_main_ui_status["enhance_action"]=original_main_ui_controller.bind_enhance_action(forge)

func _add_original_map_controls(regions: VBoxContainer) -> void:
	var original: Array = get_parent().original_maps
	if original.is_empty(): return
	var selector := OptionButton.new()
	selector.name = "MapEdition"
	selector.add_item("기존 TWILIGHT 지역")
	selector.add_item("우선 지역 · 아덴 / 오만 / 지배")
	selector.add_item("원본 통행 지역 · %d" % original.size())
	regions.add_child(selector)
	regions.move_child(selector,1)
	var search := preload("res://scripts/ui/native_touch_line_edit.gd").new()
	search.name = "OriginalMapSearch"
	search.placeholder_text = "지역 이름 또는 원본 ID"
	regions.add_child(search)
	regions.move_child(search,2)
	var populate := func() -> void:
		region_selection.clear()
		var records: Array = map_records if selector.selected == 0 else original
		for record: Dictionary in records:
			var mid: int = int(record.get("source_map_id",-1))
			if selector.selected == 1 and mid != 4 and not (mid >= 101 and mid <= 111) and not (mid >= 12852 and mid <= 12862): continue
			var title: String = str(record.name)
			if mid == 4: title = "아덴 월드 · 본토"
			if mid >= 0: title += " [%d]" % mid
			if not search.text.is_empty() and not title.contains(search.text): continue
			var index: int = region_selection.add_item(title)
			region_selection.set_item_metadata(index,str(record.id))
			if str(record.id) == str(get_parent().active_map_id): region_selection.select(index)
		if region_selection.get_selected_items().is_empty() and region_selection.item_count > 0: region_selection.select(0)
		(regions.get_node("RegionCount") as Label).text = "지역 선택  ·  %d개 지역" % region_selection.item_count
	selector.item_selected.connect(func(_index: int) -> void: populate.call())
	search.text_changed.connect(func(_text: String) -> void: populate.call())
	if get_parent().field_map is OriginalPlayableField and get_parent().field_map.uses_original_gameplay_rules():
		selector.select(1)
		populate.call()


func open_normal_card_collections(category: String,identity: String="") -> void:
	if not CARD_RULES.CATEGORIES.has(category):return
	normal_card_collection_category=category;normal_card_collection_focus=identity
	_open_window("card_collections",category+" 컬렉션","")
	if _open_original_feature("card_collection",[category,identity]):return
	normal_card_collection_view=preload("res://scripts/cards/collection_view.gd").new()
	workspace.mount(normal_card_collection_view)
	normal_card_collection_view.configure(self,category,identity)

var _fresh_collection_rows: Dictionary = {"card":{}, "item":{}}
var _collection_notice_generation: int = 0

func collection_row_unseen(kind: String, identity: String) -> bool:
	return _fresh_collection_rows[kind].has(identity)

func acknowledge_collection_row(kind: String, identity: String) -> void:
	_fresh_collection_rows[kind].erase(identity)

var _collection_notices: Array[Dictionary] = []
var _collection_notice_active: bool = false

func note_item_collection_registration(identity: String, title: String, completed: bool, lines: PackedStringArray = []) -> void:
	_fresh_collection_rows.item[identity] = true
	_queue_collection_notice(("컬렉션 완성 · " if completed else "등록 완료 · ") + title, lines if completed else PackedStringArray())

func note_card_collection_completion(identities: Array[String]) -> void:
	var runtime: Object = get_parent().get("card_collections")
	for notice: Dictionary in runtime.completion_notices(identities):
		_fresh_collection_rows.card[notice.id] = true
		_queue_collection_notice("컬렉션 완성 · " + str(notice.name),notice.lines)

## Change_Collection has two effect lines. Finish each original clip before
## the next page, including several completions from a single card reveal.
func _queue_collection_notice(title: String, lines: PackedStringArray) -> void:
	for i: int in range(0,maxi(1,lines.size()),2):
		_collection_notices.append({"title":title,"effects":"\n".join(lines.slice(i,i+2))})
	if _collection_notice_active: return
	_collection_notice_active = true
	_next_collection_notice.call_deferred(_collection_notice_generation)

func _next_collection_notice(generation: int) -> void:
	# The scene left for the character list: its end calls this once more.
	if generation != _collection_notice_generation or not is_inside_tree(): return
	if _collection_notices.is_empty():
		_collection_notice_active = false
		return
	var resume: Callable = _next_collection_notice.bind(generation).call_deferred
	if is_card_reveal_busy():
		card_reveal_stage.tree_exited.connect(resume,CONNECT_ONE_SHOT)
		return
	var notice: Dictionary = _collection_notices.pop_front()
	if is_instance_valid(original_main_ui_controller) and original_main_ui_controller.show_collection_notice(notice.title,notice.effects,resume): return
	show_message(notice.title + (" · " + notice.effects.replace("\n"," · ") if not notice.effects.is_empty() else ""))
	get_tree().create_timer(2.0).timeout.connect(resume,CONNECT_ONE_SHOT)

func refresh_normal_card_collections() -> void:
	if is_instance_valid(original_main_ui_controller) and original_main_ui_controller.has_method("refresh_feature_window"):original_main_ui_controller.refresh_feature_window("card_collection")
	if active_section=="card_collections" and is_instance_valid(normal_card_collection_view) and not normal_card_collection_view.is_queued_for_deletion():
		normal_card_collection_view.refresh()


func open_equipment_collections() -> void:
	_open_window("equipment_collections","장비 컬렉션","등록 장비 소모 · 요구 강화 일치 · 각인 구분 없음")
	# The original 523 아이템 컬렉션 window (ItemBook tables, world.item_book523);
	# the TWILIGHT guide-data view without the original tables or UI pack.
	if _open_original_feature("item_book"):return
	if _hold_original_inventory_window("아이템 컬렉션",original_main_ui_status.get("item_book_window",original_main_ui_bind_problem)):return
	open_legacy_equipment_collections()

## The TWILIGHT guide-data 장비 컬렉션 view (447 collections, equipment_collection_runtime).
func open_legacy_equipment_collections() -> void:
	_open_window("equipment_collections","장비 컬렉션","등록 장비 소모 · 요구 강화 일치 · 각인 구분 없음")
	var screen = _window_script("res://scripts/collections/equipment_collection_view.gd").new()
	workspace.mount(screen)
	screen.configure(self)

## The original 523 무기 숙련 window (source_main_mastery_window) over
## world.weapon_mastery; the existing mastery panel when it is not handled.
func open_weapon_mastery() -> void:
	_open_window("weapon_mastery","무기 숙련","")
	if _open_original_feature("weapon_mastery"):return
	open_mastery_native()

## The existing mastery panel (부분 옵션 복구 and the TWILIGHT fallback).
func open_mastery_native() -> void:
	_close_workspace()
	weapon_mastery_requested.emit()

func open_growth(section: String) -> void:
	var title: String="문양" if section=="emblems" else "수호성"
	var feature: String=section
	_open_window(section,title,"")
	# The original 523 문양 window (source_main_symbol_window) over world.growth.
	if section=="emblems" and _open_original_feature("emblems"):return
	# Resume the original choice from the saved slot. The normal opening and
	# re-entry after leaving the choice use the same growth owner.
	var growth: Variant=get_parent().get("growth") if get_parent()!=null else null
	if section=="guardians" and growth!=null:
		var pending: Dictionary=growth.state.get("pending",{})
		if pending.is_empty():
			if _open_original_feature("guardians"):return
		else:
			feature="guardian_find"
			var group_id: String=""
			for group: Dictionary in growth.config.get("guardians",[]):
				if group.nodes.any(func(row: Dictionary) -> bool:return row.id==pending.node):
					group_id=str(group.id)
					break
			if not group_id.is_empty() and _open_original_feature("guardian_find",[group_id]):return
	if _hold_original_inventory_window(title,original_main_ui_status.get(feature+"_window",original_main_ui_bind_problem)):return
	_mount_growth_view(section)

func _mount_growth_view(section: String) -> void:
	var screen := preload("res://scripts/growth/growth_view.gd").new()
	workspace.mount(screen)
	screen.configure(self,section)

## The original 523 아이템 컬렉션 window (the original ItemBook tables and
## the 96레벨 증표 컬렉션, source_main_item_book_window); false keeps the
## growth96 view.
func open_item_book() -> bool:
	_open_window("item_book","아이템 컬렉션","")
	if _open_original_feature("item_book"):return true
	if _hold_original_inventory_window("아이템 컬렉션",original_main_ui_status.get("item_book_window",original_main_ui_bind_problem)):return false
	open_growth96()
	return false

## Whether the original 아이템 컬렉션 window can mount (opens nothing).
func item_book_available() -> bool:
	return is_instance_valid(original_main_ui_controller) and original_main_ui_controller.has_method("feature_window_available") and original_main_ui_controller.feature_window_available("item_book")

func open_growth96() -> void:
	_open_window("growth96","96레벨 보상·증표","")
	growth96_view = _window_script("res://scripts/progression/growth96_view.gd").new()
	workspace.mount(growth96_view)
	growth96_view.configure(self,get_parent().growth96)

## The original 523 변신 파견 window (source_main_card_dispatch_window);
## the TWILIGHT expedition view when it is not handled.
func open_card_dispatch() -> void:
	_open_window("card_dispatch","변신 파견","")
	if _open_original_feature("card_dispatch"):return
	open_expedition()

## One original screen for both entry points. Never replace a missing
## 마법인형 page with the unrelated combined TWILIGHT expedition panel.
func open_doll_explore() -> Dictionary:
	var key: String="doll_explore"
	if not is_instance_valid(original_main_ui_controller) or not original_main_ui_controller.feature_window_available(key):
		show_message("마법인형 탐험 원본 화면 리소스가 없습니다.")
		return {"ok":false,"handled":false,"code":"source_doll_explore_ui_unavailable"}
	if not get_parent().get_expedition_catalog().ready():
		show_message("마법인형 탐험 원본 데이터가 없습니다.")
		return {"ok":false,"handled":false,"code":"source_doll_explore_catalogue_unavailable"}
	_open_window(key,"마법인형 탐험","")
	if _open_original_feature(key):return original_main_ui_status[key+"_window"]
	var failure: Dictionary=original_main_ui_status.get(key+"_window",{"ok":false,"handled":false})
	_go_back()
	show_message("마법인형 탐험 원본 화면을 열 수 없습니다.")
	return failure

func open_expedition() -> void:
	var world: Node = get_parent()
	_open_window("expedition", "인형 탐험·변신 파견·성령 수집", "원본 조건·비용·시간 · 이벤트·정산 대기")
	var screen := preload("res://scripts/expedition/source_view.gd").new()
	workspace.mount(screen)
	screen.configure(world.get_expedition_catalog(), world.expedition_owned_cards(), world.expedition_local, self)

func refresh_card_skill_awakening_growth() -> void:
	if active_section=="card_skill_awakening" and is_instance_valid(card_skill_awakening_view) and not card_skill_awakening_view.is_queued_for_deletion():card_skill_awakening_view.refresh_growth()

func _unregistered_card_source_operation(operation: String) -> Dictionary:
	var result: Dictionary=CardSourcePresentation.request(operation)
	show_message(str(result.error))
	return result

func open_native_card_craft() -> Dictionary:
	return _unregistered_card_source_operation(CardSourcePresentation.CRAFT)

func open_card_skill_growth(_category: String,_identity: String) -> Dictionary:
	return _unregistered_card_source_operation(CardSourcePresentation.GROWTH)

func source_skill_awakening_registered() -> bool:
	return is_instance_valid(original_main_ui_controller) and original_main_ui_controller.has_method("feature_window") and original_main_ui_controller.feature_window("card_awakening") != null and original_main_ui_controller.feature_window("awakening_result") != null

func source_skill_awakening_active(identity: String) -> bool:
	if not source_skill_awakening_registered() or source_awakening_result_is_open(): return false
	var page: RefCounted = original_main_ui_controller.feature_window("card_awakening")
	return page.is_open() and page.identity == identity and page.submitting

func open_card_skill_awakening(category: String, identity: String, tab: String = "skill") -> void:
	if category not in ["변신", "마법인형"] or not is_instance_valid(original_main_ui_controller) or not original_main_ui_controller.has_method("feature_window_available"):
		_unregistered_card_source_operation(CardSourcePresentation.AWAKENING)
		return
	if not original_main_ui_controller.feature_window_available("card_awakening") or not original_main_ui_controller.feature_window_available("awakening_result"):
		_unregistered_card_source_operation(CardSourcePresentation.AWAKENING)
		return
	var snapshot: Dictionary = get_parent().skill_awakening.view(identity)
	if not snapshot.get("ok", false) or snapshot.card.category != category:
		show_message(str(snapshot.get("error", "스킬 각성 대상 확인 필요")))
		return
	_open_window("card_skill_awakening", category+" 스킬 각성", "")
	if not _open_original_feature("card_awakening", [category, identity, tab]):
		_close_workspace()
		_unregistered_card_source_operation(CardSourcePresentation.AWAKENING)


## 메뉴 스킬 카드: the original 523 스킬카드 window (source_main_skill_card_window)
## over the existing skill card deck 41 feature; TWILIGHT has no other page.
func open_skill_cards() -> void:
	_open_window("skill_card523","스킬 카드","")
	if _open_original_feature("skill_cards"):return
	var note := UI.label(preload("res://scripts/ui/source523_item_identity.gd").screen_text("스킬 카드 창은 원본 523 UI 팩(SkillCard_All)이 필요합니다."),14,UI.TEXT)
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	workspace.mount(note)

## 기억 장소 (growth.travel.open): the original 523 Memory_All window
## (source_main_memory_window); false keeps the TWILIGHT page.
func open_memory_places(source: Dictionary = {}) -> bool:
	_open_window("teleport","기억 장소","")
	return _open_original_feature("memory_places",[source])

## 카드 다시 뽑기 (the HUD's 카드 교체 button; the pack-free menu tile): the original 523 CardChange_All window
## (source_main_card_change_window) over the existing card swap feature.
func open_card_change() -> void:
	_open_window("card_swap523","카드 다시 뽑기","")
	if _open_original_feature("card_change"):return
	var note := UI.label(preload("res://scripts/ui/source523_item_identity.gd").screen_text("카드 다시 뽑기 창은 원본 523 UI 팩(CardChange_All)이 필요합니다."),14,UI.TEXT)
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	workspace.mount(note)

## 메뉴 빠른 변신 / 빠른 소환: the original 523 ChangeQuick_All /
## SummonQuick_All windows (TWILIGHT 근사 favourites over the existing card
## equip, source_main_quick_card_base); TWILIGHT has no other page.
func open_quick_cards(key: String, title: String, member: String) -> void:
	_open_window(key+"523",title,"")
	if _open_original_feature(key):return
	var note := UI.label(preload("res://scripts/ui/source523_item_identity.gd").screen_text("%s 창은 원본 523 UI 팩(%s)이 필요합니다." % [title,member]),14,UI.TEXT)
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	workspace.mount(note)

func open_source_dungeons() -> void:
	_open_source_dungeons("special",0,"source_dungeons","던전")

func _open_source_dungeons(tab: String, focus: int, section: String, title: String) -> void:
	_open_window(section,title,"" if focus>0 else "입장 조건 · 목표 · 보상 · 등장 계획")
	var view = _window_script("res://scripts/dungeons/source_dungeon_view.gd").new()
	view.name = "SourceDungeonView"
	workspace.mount(view)
	# Family 0 is 시련의 탑, which is closed (trial_tower_closed.gd): the
	# fallback list starts on 특수던전 (4) instead.
	var fallback_family: int = 6 if tab=="world" else (4 if preload("res://scripts/dungeons/trial_tower_closed.gd").CLOSED else 0)
	view.prepare_native(get_parent(), fallback_family)
	# The dungeon model is released again when this window closes.
	view.tree_exiting.connect(func() -> void:
		var world: Node = get_parent()
		if is_instance_valid(world) and world.has_method("_release_idle_dungeon_model"): world._release_idle_dungeon_model())
	if is_instance_valid(original_main_ui_controller) and original_main_ui_controller.has_method("try_open_dungeon_window"):
		var native: Dictionary = original_main_ui_controller.try_open_dungeon_window(view,tab,focus)
		original_main_ui_status["dungeon_window"] = native
		if native.get("handled",false):
			if pointer_transfer != null: pointer_transfer.cancel()
			workspace.hide()
			_sync_screen_focus()
			return
		if _hold_original_inventory_window(title,native):return
		_report_original_fallback(title,native)
	view.family.select(fallback_family)
	view._refresh()
	if focus>0:
		view.hide()
		var service: RefCounted=get_parent().content523
		var quote: Dictionary=service.escaros_entry_quote()
		var box:=VBoxContainer.new()
		workspace.mount(box)
		var route: Dictionary=quote.get("route",{})
		var text: String="에스카로스 원본 입장 화면을 사용할 수 없습니다."
		if not route.is_empty():
			text+="\n%s · Lv %d · 아데나 %d" % [str(route.land_name),int(route.min_level),int(route.cost)]
		var notice:=UI.label(text,14,UI.TEXT)
		notice.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
		box.add_child(notice)
		if not route.is_empty():
			var enter:=UI.button("입장",func() -> void:
				var checked: Dictionary=service.escaros_entry_quote()
				if not checked.get("ok",false):show_message(str(checked.reason));return
				FixedReview.request(self,"에스카로스 · 입장","%s · 아데나 %d" % [str(route.land_name),int(route.cost)],"입장",func(_count: int) -> void:
					var result: Dictionary=await get_parent().run_dungeon_loading(Callable(service,"enter_escaros_loading"),func(_arrival: Dictionary) -> void: _close_workspace())
					if result.get("ok",false):show_message("에스카로스에 입장했습니다.")
					else:show_message(str(result.get("reason","에스카로스 입장 불가")))),Vector2(0,43))
			box.add_child(enter)


func refresh_source_dungeon_progress() -> void:
	if active_section not in ["source_dungeons","content523"] or dungeon_progress_refresh_pending: return
	dungeon_progress_refresh_pending = true
	call_deferred("_refresh_source_dungeon_progress_deferred")

func _refresh_source_dungeon_progress_deferred() -> void:
	dungeon_progress_refresh_pending = false
	if active_section not in ["source_dungeons","content523"] or not is_instance_valid(workspace): return
	if is_instance_valid(original_main_ui_controller) and original_main_ui_controller.dungeon_window_is_open():
		original_main_ui_controller.refresh_dungeon_window()
		return
	var view: Node = workspace.find_child("SourceDungeonView",true,false)
	if is_instance_valid(view) and not view.is_queued_for_deletion(): view._select(int(view.selected))

## No button leads here (user decision 2026-12-24); kept with the saved records.
func open_halphas_star_enchant(category: String, identity: String) -> void:
	var snapshot: Dictionary = HalphasStarEnchant.from_world(get_parent(), category, identity)
	if not snapshot.ok:
		show_message(str(snapshot.get("error", "성급 강화 대상이 아닙니다")))
		return
	_open_window("halphas_star_enchant", "해방된 할파스 성급 강화", "")
	var scroll := ScrollContainer.new()
	scroll.name = "HalphasStarEnchantScroll"
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	workspace.mount(scroll)
	var view := preload("res://scripts/ui/halphas_star_enchant_view.gd").new()
	scroll.add_child(view)
	view.configure(get_parent(), category, identity)
	workspace.register_scroll_drag(scroll, view)

func open_combinations() -> void:
	_open_window("combinations","조합","") # UITextData 49164
	var scroll:=ScrollContainer.new();scroll.name="CombinationScroll"
	scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	workspace.mount(scroll)
	var view: Control=preload("res://scripts/combinations/view.gd").new();scroll.add_child(view);view.configure(self)
	workspace.register_scroll_drag(scroll,view)

func open_half_elixir(item_name: String = "") -> void:
	_open_window("half_elixir", "하프 엘릭서", "사용 포인트 충전과 능력치 투자·확장·초기화를 구분합니다.")
	if _open_original_feature("half_elixir",[] if item_name.is_empty() else [item_name]):return
	var view = preload("res://scripts/growth/half_elixir_view.gd").new()
	workspace.mount(view)
	view.configure(self)
	if not item_name.is_empty(): view.offer_item(item_name)


func open_titles523() -> void:
	_open_window("titles","작위 심사","")
	if _open_original_feature("titles"):return
	var screen := preload("res://scripts/titles/title_view523.gd").new()
	workspace.mount(screen)
	screen.configure(self)
## The original 호칭 tab's 개인 호칭 button: the personal title editor
## (no original editor scene in the 523 UI pack) opened on its section.
func open_personal_title523() -> void:
	_open_window("titles","개인 호칭","")
	var screen := preload("res://scripts/titles/title_view523.gd").new()
	screen.personal_open=true
	workspace.mount(screen)
	screen.configure(self)
## 토템 삭제 (사용자 결정 2026-12-08, docs/TOTEM523_REMOVAL.md): neither the
## original totem window nor the TWILIGHT totem view opens any more.
func open_totems(_original: bool = true, _totem_id: int = 0) -> void:
	pass

func refresh_totems() -> void:
	if is_instance_valid(original_main_ui_controller) and original_main_ui_controller.has_method("refresh_feature_window"):original_main_ui_controller.refresh_feature_window("totems")
	if active_section == "totems" and is_instance_valid(totem_view) and not totem_view.is_queued_for_deletion() and totem_view.content != null:
		totem_view._refresh()
## The original 523 미스터리 카드 합성 window (source_main_mystery_card_window)
## for owned mystery card `item_name`; false (nothing opens) for any other
## item or without the UI pack, and the 몬스터 도감 opens as before.
func open_mystery_card523(item_name: String) -> bool:
	if not is_instance_valid(original_main_ui_controller) or not original_main_ui_controller.has_method("feature_window_available"):return false
	if not original_main_ui_controller.feature_window_available("mystery_card") or load("res://scripts/ui/original_ui/source_main_mystery_card_window.gd").mystery_action(get_parent(),item_name).is_empty():return false
	_open_window("mystery_card","미스터리 카드 합성","")
	return _open_original_feature("mystery_card",[item_name])

func open_monsterbook523() -> void:
	if not MONSTERBOOK_RUNTIME.progression_enabled(): return
	_open_window("monsterbook523", "몬스터 도감", "처치 누적 · 단계 등록 · 옵션 · 보상 기록")
	if _open_original_feature("monsterbook"):return
	var screen := preload("res://scripts/monsterbook/monsterbook523_panel.gd").new()
	workspace.mount(screen)
	screen.configure(get_parent())
func open_protection523() -> void:
	_open_window("protection523","불멸·파멸의 가호","보유 · 명예 코인 사용 · 제작과 영구 호칭")
	var scroll := ScrollContainer.new()
	scroll.name = "ProtectionFullScroll"
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	workspace.mount(scroll)
	var view := preload("res://scripts/protection/protection523_panel.gd").new()
	scroll.add_child(view)
	view.configure(self)


## The original 523 질서의 연금 window (RefineScene, source_main_refine_window).
## The offline mode without a selected UI pack uses the existing panel.
func open_refine523(choose: bool=true) -> void:
	_open_window("refine523","질서의 연금","")
	var native: Dictionary = {"ok":false,"code":"source_refine_window_controller_unavailable"}
	if is_instance_valid(original_main_ui_controller) and original_main_ui_controller.has_method("try_open_refine_window"):
		native = original_main_ui_controller.try_open_alchemy_window(get_parent()) if choose and original_main_ui_controller.has_method("try_open_alchemy_window") else original_main_ui_controller.try_open_refine_window(get_parent())
	original_main_ui_status["refine_window"] = native
	if native.get("handled",false):
		if pointer_transfer != null: pointer_transfer.cancel()
		workspace.hide()
		_sync_screen_focus()
		return
	if _hold_original_inventory_window("질서의 연금",native):return
	_mount_bless_refine_panel()

## 메뉴 대장간: the original 523 Forge_All window (source_main_forge_window)
## over the existing 대장간 연마 feature; the 용해·질서의 연금 panel (its
## [대장간 연마] list) without the UI pack.
func open_forge() -> void:
	_open_window("forge523","대장간","")
	if _open_original_feature("forge"):return
	if _hold_original_inventory_window("대장간",original_main_ui_status.get("forge_window",original_main_ui_bind_problem)):return
	_mount_bless_refine_panel()

func open_bless_refine523(entry_solvent_uid: String="") -> void:
	if entry_solvent_uid.is_empty():
		open_refine523(false)
		return
	if requires_original_inventory_ui():
		show_message("원본 용해제 대상 선택 화면이 연결되지 않았습니다. 용해제는 그대로 보관됩니다.")
		return
	_mount_bless_refine_panel(entry_solvent_uid)

func open_selected_solvent(reference: String) -> Dictionary:
	var result: Dictionary={"handled":true,"saved":false,"consumed":0}
	var service=preload("res://scripts/refine523/bless_refine523_service.gd")
	var exact: Dictionary=service.solvent_from_reference(get_parent(),reference)
	if exact.is_empty():
		result["reason"]="선택한 원본 용해제의 보유·잠금·기간을 다시 확인하세요"
		return result
	if is_instance_valid(original_main_ui_controller) and original_main_ui_controller.dissolve_confirm_available():
		if not original_inventory_is_open():toggle_inventory()
		if original_inventory_is_open():
			original_main_ui_controller.close_inventory_search()
			original_main_ui_controller.cancel_inventory_move()
			lineage_inventory_ui.begin_solvent_target(reference,int(exact.spec.method))
			result["silent"]=true
			return result
	if not requires_original_inventory_ui() and not str(exact.uid).is_empty() and int(exact.spec.method) in [24,34]:
		_mount_bless_refine_panel(str(exact.uid))
		result["silent"]=true
		return result
	result["reason"]="원본 용해제 대상 선택 화면을 열 수 없습니다 · 아이템 보존"
	return result

func _mount_bless_refine_panel(entry_solvent_uid: String="") -> void:
	_open_window("bless_refine523","용해 · 질서의 연금","원본523 축복의 가루 용해 · 상급 축복의 가루 질서의 연금")
	var scroll := ScrollContainer.new()
	scroll.name = "BlessRefine523Scroll"
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	workspace.mount(scroll)
	var view := preload("res://scripts/refine523/bless_refine523_panel.gd").new()
	scroll.add_child(view)
	view.configure(self,entry_solvent_uid)

func open_native_smelt523(offer:Dictionary)->bool:
	var heading: String="속성 세공" if offer.get("kind")=="elemental_smith" else "장비 제련"
	return _open_native_enchant_offer(offer,heading,"try_open_smelt_window")

func open_native_element_management523(offer: Dictionary) -> bool:
	var header: String="속성 변환" if offer.get("kind")=="element_convert" else "속성 제거"
	return _open_native_enchant_offer(offer,header,"try_open_element_management_window")

func _open_native_enchant_offer(offer: Dictionary, header: String, method: String) -> bool:
	if not is_instance_valid(original_main_ui_controller) or not original_main_ui_controller.has_method(method):return false
	_open_window("enhance",header,"원본 장비와 재료를 선택합니다")
	var result: Dictionary=original_main_ui_controller.call(method,offer)
	original_main_ui_status["enchant_window"]=result
	if result.get("ok",false):
		if pointer_transfer!=null:pointer_transfer.cancel()
		workspace.hide()
		_sync_screen_focus()
		return true
	_close_workspace()
	return false

func open_equipment523(_snapshot: Dictionary) -> void:
	show_message("원본 장비 가공 UI 연결 대기 · 거래 데이터와 소유 상태 보존")

func equipment523_refresh(snapshot: Dictionary) -> void:
	if is_instance_valid(equipment523_view): equipment523_view.call("set_snapshot",snapshot)

func equipment523_quote_result(result: Dictionary) -> void:
	if is_instance_valid(equipment523_view): equipment523_view.call("show_quote",result)

func equipment523_action_result(result: Dictionary) -> void:
	if is_instance_valid(equipment523_view): equipment523_view.call("show_result",result)
# Original CSB presentation is supplied by the UI owner. These adapters do not
# create forms, select content from filenames, or implement service operations.
var original_ui_runtime_presenter: Node
var original_main_ui_controller: Node
var _original_npc_dialogue_owner: WeakRef
var _original_system_message_priority: int=LOCAL_SYSTEM_MESSAGE_PRIORITY_ESTIMATE
var _original_system_message_routing: Dictionary={"kind":"TWILIGHT_ESTIMATE","field":"local_show_message_priority","value":2,"original_rule_confirmed":false}
var original_main_ui_status: Dictionary={}
var _original_main_map_value: String=""
var _original_main_has_map_name: bool=false
var _original_world_map_inputs: Dictionary={}
var _original_icon_scene_provider: Callable
var _original_npc_portrait_inputs: Dictionary={}

func bind_original_npc_dialogue_portrait(context_provider: Callable, image_provider: Callable) -> Dictionary:
	if not context_provider.is_valid() or not image_provider.is_valid():return {"ok":false,"code":"source_npc_portrait_context_and_image_providers_required"}
	_original_npc_portrait_inputs={"context_provider":context_provider,"image_provider":image_provider}
	if not is_instance_valid(original_main_ui_controller):return {"ok":true,"registered":true,"source_controller_pending":true,"authoritative_mobile_npc_class_context_required":true}
	var result: Dictionary=original_main_ui_controller.bind_npc_dialogue_portrait(context_provider,image_provider)
	original_main_ui_status["npc_portrait_registration"]=result
	if result.get("ok",false) and original_main_ui_controller.npc_dialogue_is_open():
		var owner: Object=_original_npc_dialogue_owner.get_ref() if _original_npc_dialogue_owner!=null else null
		if owner is Control and owner.get("source_dialogue_model") is Dictionary:_on_source_npc_dialogue_resolved(owner.get("source_dialogue_model"),owner)
	return result

func bind_original_icon_scene_provider(provider: Callable) -> Dictionary:
	if not provider.is_valid():return {"ok":false,"code":"source_native_icon_scene_provider_required"}
	_original_icon_scene_provider=provider
	if is_instance_valid(original_main_ui_controller):original_main_ui_controller.refresh_source_icons()
	return {"ok":true,"registered":true,"original_scene_registration_and_playback_required":true,"game_state_written":false}

func original_quickslot_hit_at(viewport_point: Vector2) -> Dictionary:
	return original_main_ui_controller.quickslot_hit_at(viewport_point) if is_instance_valid(original_main_ui_controller) else {}

func original_quickslot_control(visible_index: int) -> Control:
	if is_instance_valid(original_main_ui_controller):
		var native: Control=original_main_ui_controller.quickslot_control(visible_index)
		if is_instance_valid(native):return native
	return v20_quickslot_buttons[visible_index] if visible_index>=0 and visible_index<v20_quickslot_buttons.size() else null

func original_skill_window_hit_at(viewport_point: Vector2) -> Dictionary:
	return original_main_ui_controller.skill_window_hit_at(viewport_point) if is_instance_valid(original_main_ui_controller) and original_main_ui_controller.has_method("skill_window_hit_at") else {}

func original_skill_window_is_open() -> bool:
	return is_instance_valid(original_main_ui_controller) and original_main_ui_controller.has_method("skill_window_is_open") and original_main_ui_controller.skill_window_is_open()

func original_skill_window_gesture_is_live(epoch: int) -> bool:
	return is_instance_valid(original_main_ui_controller) and original_main_ui_controller.skill_window_gesture_is_live(epoch)

func original_skill_window_gesture_tap(epoch: int, skill_id: String, release: Vector2, open_detail: bool = false) -> void:
	if is_instance_valid(original_main_ui_controller):original_main_ui_controller.skill_window_gesture_tap(epoch,skill_id,release,open_detail)

func original_skill_window_gesture_scroll(epoch: int, delta_y: float) -> void:
	if is_instance_valid(original_main_ui_controller):original_main_ui_controller.skill_window_gesture_scroll(epoch,delta_y)

func original_inventory_is_open() -> bool:
	return is_instance_valid(original_main_ui_controller) and original_main_ui_controller.inventory_is_open()

func original_inventory_refresh_actions() -> Dictionary:
	return original_main_ui_controller.inventory_refresh_actions() if original_inventory_is_open() and original_main_ui_controller.has_method("inventory_refresh_actions") else {}

func original_ui_font(path: String) -> FontFile:
	return original_main_ui_controller.original_font(path) if is_instance_valid(original_main_ui_controller) and original_main_ui_controller.has_method("original_font") else null

func original_inventory_name_hint_context(reference: String) -> Dictionary:
	return original_main_ui_controller.inventory_name_hint_context(reference) if original_inventory_is_open() else {}

func reward_choice_blocks_pointer() -> bool:
	var dialog: Variant=get_meta("patch523_reward_choice",null) if has_meta("patch523_reward_choice") else null
	return is_instance_valid(dialog) and not dialog.is_queued_for_deletion()

func original_inventory_hit_at(viewport_point: Vector2) -> Dictionary:
	if not original_inventory_is_open() or _source_modal_owns_pointer():return {}
	# A window opened over the open bag owns its own pixels.
	if original_inventory_covered_at(viewport_point):return {}
	var hit: Dictionary=original_main_ui_controller.inventory_hit_at(viewport_point)
	if not hit.is_empty():hit["source_native"]=true
	return hit

## The original bag stays open under a TWILIGHT workspace window (전체 메뉴,
## workspace screens). Those draw below the original bag's layer, so the bag
## is hidden while one is shown and shown again when it closes; it still
## closes only by its own X.
func _sync_original_bag_cover() -> void:
	if not is_instance_valid(original_main_ui_controller) or not original_main_ui_controller.has_method("set_inventory_shown"):return
	original_main_ui_controller.set_inventory_shown(not (workspace != null and workspace.visible and active_section != "inventory"))

## True when a window opened after the original bag (an original window above
## it, or the TWILIGHT workspace) covers `viewport_point`.
func original_inventory_covered_at(viewport_point: Vector2) -> bool:
	if not original_inventory_is_open():return false
	if workspace != null and workspace.is_visible_in_tree() and active_section != "inventory" and Rect2(Vector2.ZERO,workspace.size).has_point(workspace.get_global_transform_with_canvas().affine_inverse()*viewport_point):return true
	return original_main_ui_controller.has_method("inventory_covered_at") and original_main_ui_controller.inventory_covered_at(viewport_point)

func original_source_pointer_capture_blocked(viewport_point: Vector2) -> bool:
	if not is_instance_valid(original_main_ui_controller):return false
	if _source_modal_owns_pointer():return true
	if original_drop_confirm_is_open():return true
	if original_main_ui_controller.has_method("dissolve_confirm_is_open") and original_main_ui_controller.dissolve_confirm_is_open():return true
	if original_main_ui_controller.world_map_is_open():return true
	if original_main_ui_controller.npc_dialogue_is_open():return true
	if original_main_ui_controller.inventory_search_is_open():return true
	if original_main_ui_controller.crafting_search_is_open():return true
	if original_main_ui_controller.inventory_lock_blocks_point(viewport_point):return true
	if original_main_ui_controller.character_blocks_point(viewport_point):return true
	if original_main_ui_controller.dungeon_blocks_point(viewport_point):return true
	if original_main_ui_controller.workspace_controls_block_point(viewport_point):return true
	return original_main_ui_controller.inventory_blocks_point(viewport_point)

## An original window lies over this point: the quick slots, the HUD and the
## field below it must not take the press.
func original_window_covers_point(viewport_point: Vector2) -> bool:
	return is_instance_valid(original_main_ui_controller) and original_main_ui_controller.has_method("window_covers_point") and original_main_ui_controller.window_covers_point(viewport_point)

## What lies over the field now ("" for nothing): a held charge ends when
## another one opens (pointer_transfer.gd).
func open_layer() -> String:
	if is_card_reveal_busy() or is_option_awakening_busy() or reward_choice_blocks_pointer() or is_enhancement_presenting(): return "presenting"
	if _source_modal_owns_pointer() or original_drop_confirm_is_open(): return "modal"
	for dialog: Node in $Root.get_children():
		if dialog.name in ["TwilightConfirmation","SpellGroupConversionView"] and dialog.visible: return "dialog"
	var window: String = original_main_ui_controller.open_window_name() if is_instance_valid(original_main_ui_controller) else ""
	if window.is_empty() and is_instance_valid(original_main_ui_controller) and original_main_ui_controller.emblem_window_is_open(): window = "emblem"
	return active_section + window

func _source_modal_owns_pointer() -> bool:
	return is_instance_valid(original_main_ui_controller) and original_main_ui_controller.has_method("modal_owns_pointer") and original_main_ui_controller.modal_owns_pointer()

func original_drop_confirm_is_open() -> bool:
	return is_instance_valid(original_main_ui_controller) and original_main_ui_controller.has_method("drop_confirm_is_open") and original_main_ui_controller.drop_confirm_is_open()

## The selected pack's original keypad and message box. The offline bag
## without a selected pack uses its existing confirmation.
## `on_confirm(count)` performs the transfer.
func confirm_ground_drop(item_name: String, item_class_id: int, maximum: int, on_confirm: Callable) -> Dictionary:
	if pointer_transfer != null: pointer_transfer.cancel()
	if is_instance_valid(original_main_ui_controller) and original_main_ui_controller.has_method("try_open_drop_confirm"):
		var opened: Dictionary=original_main_ui_controller.try_open_drop_confirm(item_name,item_class_id,maximum,on_confirm)
		if opened.get("handled",false):return opened
	if requires_original_inventory_ui():
		show_message("원본 내려놓기 확인창을 열 수 없습니다.")
		return {"ok":false,"handled":false,"code":"source_ground_drop_confirmation_unavailable"}
	var dialog: Control=confirm_action("바닥에 내려놓기","%s을(를) 바닥에 내려놓으시겠습니까?%s" % [item_name,"\n보유 %d개 중 내려놓을 수량을 정하세요." % maximum if maximum > 1 else ""],"내려놓기",on_confirm,maximum if maximum > 1 else 0,false,func(count: int) -> String: return "%s을(를) 바닥에 내려놓으시겠습니까?\n%s" % [item_name,QuantityReview.count_line(item_name,count)])
	return {"ok":dialog != null,"handled":dialog != null,"member":"twilight_confirmation"}

func confirm_inventory_delete(item_name: String, item_class_id: int, maximum: int, on_confirm: Callable) -> Dictionary:
	if original_drop_confirm_is_open():return {"ok":false,"handled":false}
	if pointer_transfer != null:
		pointer_transfer.cancel()
		pointer_transfer.reset_tap_history()
	if is_instance_valid(original_main_ui_controller):
		original_main_ui_controller.close_item_tooltip()
		var original: Dictionary=original_main_ui_controller.try_open_drop_confirm(item_name,item_class_id,maximum,on_confirm,true)
		if original.get("handled",false):return original
	if requires_original_inventory_ui():
		show_message("원본 아이템 삭제 확인창을 열 수 없습니다.")
		return {"ok":false,"handled":false,"code":"source_inventory_delete_confirmation_unavailable"}
	for dialog: Node in $Root.get_children():
		if dialog.name=="TwilightConfirmation" and not dialog.is_queued_for_deletion():return {"ok":false,"handled":false}
	var made: Control=confirm_action("아이템 영구 삭제","%s을(를) 영구 삭제하시겠습니까? 삭제한 아이템은 되돌릴 수 없습니다." % item_name,"삭제",on_confirm,maximum if maximum>1 else 0,false,func(count: int) -> String: return "%s을(를) 영구 삭제하시겠습니까? 삭제한 아이템은 되돌릴 수 없습니다.\n%s" % [item_name,QuantityReview.count_line(item_name,count)])
	return {"ok":made!=null,"handled":made!=null,"member":"twilight_confirmation"}

func original_inventory_scroll_by(screen_delta_y: float) -> Dictionary:
	return original_main_ui_controller.inventory_scroll_by(screen_delta_y) if original_inventory_is_open() and original_main_ui_controller.has_method("inventory_scroll_by") else {}

func original_inventory_gesture_bounds() -> Control:
	return original_main_ui_controller.inventory_gesture_bounds() if original_inventory_is_open() else null

func original_inventory_select(reference: String) -> Dictionary:
	if not original_inventory_is_open():return {"ok":false,"code":"source_inventory_not_open"}
	return original_main_ui_controller.inventory_select(reference)

func original_inventory_move_pending() -> bool:
	return original_inventory_is_open() and original_main_ui_controller.has_method("inventory_move_pending") and original_main_ui_controller.inventory_move_pending()

func original_inventory_activate_selected(reference: String) -> Dictionary:
	if not original_inventory_is_open():return {"ok":false,"code":"source_inventory_not_open"}
	return original_main_ui_controller.inventory_activate_selected(reference)

func _restore_current_inventory_view(reason: Dictionary) -> void:
	# Diagnostics must not keep a retired native scene's textures/controls.
	original_main_ui_status["inventory"]=_inventory_status_summary(reason)
	if is_instance_valid(lineage_inventory_ui):lineage_inventory_ui.cancel_solvent_target()
	if active_section!="inventory":return
	if requires_original_inventory_ui():
		_close_workspace()
		_report_inventory_ui_unavailable(reason)
		return
	_report_original_fallback("가방",reason)
	# Restore the same current bag after an unsupported native state. This
	# adds no alternate form, asset lookup, selection, ownership or save logic.
	if pointer_transfer!=null:pointer_transfer.cancel()
	if workspace!=null:workspace.show()
	lineage_inventory_ui.show()
	lineage_inventory_ui.show_inventory()

func _original_inventory_closed() -> void:
	original_main_ui_status["inventory"]={"ok":true,"closed":true,"handled":false}
	if is_instance_valid(lineage_inventory_ui):lineage_inventory_ui.cancel_solvent_target()
	if pointer_transfer!=null:pointer_transfer.cancel()
	if active_section=="inventory" and workspace!=null and not workspace.visible:active_section=""

func _inventory_status_summary(reason: Dictionary) -> Dictionary:
	var summary: Dictionary={}
	for key: String in ["ok","handled","closed","code","error","status","member","reference"]:
		var value: Variant=reason.get(key)
		if value is String or value is bool or value is int or value is float:summary[key]=value
	return summary

func _retire_original_menu_status() -> void:
	for section: String in ["inventory","character_equipment","character_stats","quest_window","shop_window","change_window","npc_dialogue","enhance_action","quest_controls","emblem_window","domination_window","status_board","acquisition_popup"]:
		if not original_main_ui_status.has(section):continue
		var previous: Variant=original_main_ui_status[section]
		var summary: Dictionary=_inventory_status_summary(previous) if previous is Dictionary else {}
		summary.merge({"closed":true,"handled":false},true)
		original_main_ui_status[section]=summary

func bind_original_world_map(image_adapter: RefCounted, context_provider: Callable, input_handler: Callable) -> Dictionary:
	if image_adapter==null or not context_provider.is_valid() or not input_handler.is_valid():return {"ok":false,"code":"source_world_map_existing_owner_inputs_required"}
	if not is_instance_valid(original_main_ui_controller):
		_original_world_map_inputs={"image_adapter":image_adapter,"context_provider":context_provider,"input_handler":input_handler}
		return {"ok":true,"registered":true,"waiting_for_main_ui":true,"complete_screen_contract":false}
	var result: Dictionary=original_main_ui_controller.bind_world_map(image_adapter,context_provider,input_handler)
	if result.get("ok",false):_original_world_map_inputs={"image_adapter":image_adapter,"context_provider":context_provider,"input_handler":input_handler}
	return result

func _bind_selected_original_main_ui() -> void:
	_bind_selected_original_main_ui_once()
	_require_original_ui_or_validation()

## Without a bound original UI the world is held behind one notice screen
## (original_ui_required_gate.gd); only a repository validation run continues.
var original_ui_required_gate: Control
func _require_original_ui_or_validation() -> void:
	var bound: bool=is_instance_valid(original_main_ui_controller) and original_main_ui_bind_problem.is_empty()
	if ORIGINAL_UI_REQUIRED.play_allowed(bound, preload("res://scripts/maps/legacy_layout_policy.gd").validation_script()):return
	var code: String=str(original_main_ui_bind_problem.get("code",original_main_ui_bind_problem.get("error","")))
	show_original_ui_required(_original_fallback_text(code))

func show_original_ui_required(reason: String) -> void:
	print("ORIGINAL_UI_REQUIRED ",JSON.stringify({"reason":reason}))
	if not is_instance_valid(original_ui_required_gate):
		original_ui_required_gate=ORIGINAL_UI_REQUIRED.new(reason)
		$Root.add_child(original_ui_required_gate)
	$Root.move_child(original_ui_required_gate,-1)
	var world: Node=get_parent()
	if world!=null and world!=get_tree().root:world.process_mode=Node.PROCESS_MODE_DISABLED

func _bind_selected_original_main_ui_once() -> void:
	var selected: Dictionary=preload("res://scripts/ui/original_ui/source_main_selection.gd").selected_pack()
	_original_main_selection_expected=selected.get("selected",false)
	if not selected.get("selected",false):
		original_main_ui_bind_problem={"ok":false,"code":"source_ui_addon_not_selected"}
		print("ORIGINAL_UI_BIND ",JSON.stringify(original_main_ui_bind_problem))
		return
	if not selected.get("ok",false):
		original_main_ui_status=selected
		original_main_ui_bind_problem=_inventory_status_summary(selected)
		print("ORIGINAL_UI_BIND ",JSON.stringify(original_main_ui_bind_problem))
		return
	original_main_ui_status=bind_original_main_ui(selected.pack)
	original_main_ui_bind_problem={} if original_main_ui_status.get("ok",false) else _inventory_status_summary(original_main_ui_status)
	if original_main_ui_status.get("ok",false):_schedule_loading_scope_rebuild(selected.pack)
	print("ORIGINAL_UI_BIND ",JSON.stringify(original_main_ui_bind_problem if not original_main_ui_bind_problem.is_empty() else {"ok":true}))

## The boot loading screen skips its original indicator when the small
## loading-scope cache is missing (source_loading_scope.gd). Once the world
## runs, the scope is written from the full bake this pack already opened and
## verified, so the next boot draws it again. Deferred past the first seconds
## of play; nothing is written when the scope is already present.
const LOADING_SCOPE_REBUILD_DELAY_SECONDS: float=15.0
var loading_scope_rebuild: Dictionary={}
## The account lobby's scope (source_lobby_scope.gd, the original 523
## character screens) is written the same way, so the next start opens the
## original lobby without the full bake.
var lobby_scope_rebuild: Dictionary={}
func _schedule_loading_scope_rebuild(pack: RefCounted) -> void:
	var scope: Script=preload("res://scripts/ui/original_ui/source_loading_scope.gd")
	var lobby: Script=preload("res://scripts/ui/original_ui/source_lobby_scope.gd")
	if pack==null:return
	var sha: String=str(pack.get("manifest_sha256"))
	var loading_missing: bool=not scope.present(sha)
	var lobby_missing: bool=not lobby.present(sha) and pack.get("manifest") is Dictionary and pack.manifest.get("scenes",{}).has("UI/CharacterSelectScene.csb")
	if not loading_missing and not lobby_missing:return
	var weak: WeakRef=weakref(pack)
	get_tree().create_timer(LOADING_SCOPE_REBUILD_DELAY_SECONDS).timeout.connect(func() -> void:
		var held: Variant=weak.get_ref()
		if held!=null and is_inside_tree():
			if loading_missing:
				loading_scope_rebuild=scope.rebuild_from(held)
				preload("res://scripts/boot/boot_progress_log.gd").mark("original_ui_loading_scope_rebuild",loading_scope_rebuild)
			if lobby_missing:
				lobby_scope_rebuild=lobby.rebuild_from(held)
				preload("res://scripts/boot/boot_progress_log.gd").mark("original_ui_lobby_scope_rebuild",lobby_scope_rebuild))

## Why the original UI did not bind at all (empty once it did).
var original_main_ui_bind_problem: Dictionary={"ok":false,"code":"source_ui_not_bound_yet"}
var _original_main_selection_expected: bool=false

func requires_original_inventory_ui() -> bool:
	return _original_main_selection_expected or is_instance_valid(original_main_ui_controller)

func _report_inventory_ui_unavailable(reason: Dictionary) -> void:
	_report_original_window_unavailable("가방",reason)

## While the original UI is in use, a window whose original form cannot open
## is refused with a reason: the TWILIGHT window never stands in for it
## (user rule 2026-12-08: original resources only, explicit failure).
func _hold_original_inventory_window(window: String, reason: Dictionary) -> bool:
	if not requires_original_inventory_ui():return false
	_close_workspace()
	_report_original_window_unavailable(window,reason)
	return true

func _report_original_window_unavailable(window: String, reason: Dictionary) -> void:
	print("ORIGINAL_UI_BLOCKED ",JSON.stringify({"window":window,"reason":_inventory_status_summary(reason)}))
	show_message("원본 %s 화면을 열 수 없습니다. 설정에서 UI 추가 리소스를 확인하세요." % window)

## A window that opened as the TWILIGHT window instead of its original one:
## the reason goes to the log (logcat) and a short line to the player.
func _report_original_fallback(window: String, reason: Dictionary) -> void:
	var code: String=str(reason.get("code",reason.get("error","")))
	print("ORIGINAL_UI_FALLBACK ",JSON.stringify({"window":window,"reason":_inventory_status_summary(reason),"ui_addon_sha256":OS.get_environment("TWILIGHT_SOURCE_UI_SHA256")}))
	show_message("%s: 원본 창 대신 TWILIGHT 창 · %s" % [window,_original_fallback_text(code)])

## An older UI add-on lacks the window's CSB members (or carries a different
## Inventory_All): the player is told to update it.
const OUTDATED_UI_ADDON_TEXT: String="UI 추가 리소스가 오래되었습니다 → 설정에서 UI 추가 리소스를 업데이트하세요"

static func _original_fallback_text(code: String) -> String:
	if code.ends_with("_member_missing") or code.ends_with("_identity_mismatch") or code=="source_inventory_original_pack_scope_unavailable":return OUTDATED_UI_ADDON_TEXT
	var known: Dictionary={
		"source_ui_addon_not_selected":"원작 메인 화면(UI) 추가 리소스가 설치·선택되지 않음",
		"source_ui_selection_pair_required":"UI 추가 리소스 경로·SHA가 함께 지정되지 않음",
		"source_ui_not_bound_yet":"원본 UI가 아직 연결되지 않음",
		"source_main_not_configured":"원본 메인 화면이 준비되지 않음",
		"source_inventory_view_detail_not_supported":"아이템 상세 화면이 열린 상태",
	}
	return str(known.get(code,code if not code.is_empty() else "사유 미상"))

func bind_original_main_ui(source_pack: RefCounted) -> Dictionary:
	var reopen_character: bool=is_instance_valid(original_main_ui_controller) and original_main_ui_controller.character_is_open()
	var reopen_dialogue: bool=is_instance_valid(original_main_ui_controller) and original_main_ui_controller.npc_dialogue_is_open()
	var reopen_log: bool=is_instance_valid(original_main_ui_controller) and original_main_ui_controller.feature_window_is_open("combat_log")
	var candidate=load("res://scripts/ui/original_ui/source_main_hud.gd").new()
	candidate.name="OriginalMainGameHUD"
	add_child(candidate)
	var configured: Dictionary=candidate.configure(source_pack,self,$Root)
	if not configured.get("ok",false):
		candidate.release(true)
		candidate.queue_free()
		if is_instance_valid(original_main_ui_controller):original_main_ui_controller.sync_legacy_visibility()
		return configured
	candidate.update_currency_balances(currency_balances)
	if _original_main_has_map_name:candidate.update_map_name(_original_main_map_value)
	if not _player_values.is_empty():
		var mounted: Dictionary=candidate.callv("update_player",_player_values)
		if not mounted.get("ok",false):
			candidate.release(true)
			candidate.queue_free()
			if is_instance_valid(original_main_ui_controller):original_main_ui_controller.sync_legacy_visibility()
			return mounted
	if is_instance_valid(original_main_ui_controller):
		original_main_ui_controller.release(false)
		original_main_ui_controller.queue_free()
	original_main_ui_controller=candidate
	_source_chrome = SourceChrome.build(source_pack)
	_source_chrome_theme = UI.make_theme()
	SourceChrome.apply_theme(_source_chrome_theme,_source_chrome)
	$Root.theme = _source_chrome_theme
	if is_instance_valid(lineage_inventory_ui): lineage_inventory_ui.theme = _source_chrome_theme
	if is_instance_valid(lineage_side_ui) and is_instance_valid(lineage_side_ui.character_panel):
		lineage_side_ui.character_panel.theme = _source_chrome_theme
	for panel: Control in [workspace,companion_window,detail_window]:
		if is_instance_valid(panel): panel.bind_source_chrome(_source_chrome,_source_chrome_theme)
	var world: TwilightWorld = get_parent() as TwilightWorld
	if world != null and is_instance_valid(world.monsters_root):
		for monster: Node in world.monsters_root.get_children():
			if monster is TwilightMonster: monster.apply_original_name_font()
	# Name cards built before the pack mounted (player, NPCs, floor items)
	# take the original font now instead of keeping the fallback.
	preload("res://scripts/ui/original_ui/source_name_card.gd").refont(get_tree(), original_world_name_font())
	_refresh_menu_action_art()
	candidate.inventory_return_to_current_requested.connect(_restore_current_inventory_view)
	candidate.inventory_closed.connect(_original_inventory_closed)
	candidate.world_image_clicked.connect(func(payload: Dictionary) -> void: original_world_map_image_clicked.emit(payload))
	var map_registration: Dictionary={}
	if not _original_world_map_inputs.is_empty():
		map_registration=candidate.bind_world_map(_original_world_map_inputs.image_adapter,_original_world_map_inputs.context_provider,_original_world_map_inputs.input_handler)
	var npc_portrait_registration: Dictionary={}
	if not _original_npc_portrait_inputs.is_empty():npc_portrait_registration=candidate.bind_npc_dialogue_portrait(_original_npc_portrait_inputs.context_provider,_original_npc_portrait_inputs.image_provider)
	candidate.sync_legacy_visibility()
	candidate.refresh_quickslots()
	var system_message: Dictionary=candidate.set_system_message_priority(_original_system_message_priority,_original_system_message_routing)
	if reopen_character:open_character()
	if reopen_log:open_combat_log()
	if reopen_dialogue:
		var owner: Object=_original_npc_dialogue_owner.get_ref() if _original_npc_dialogue_owner!=null else null
		if owner is Control and owner.get("source_dialogue_model") is Dictionary:_on_source_npc_dialogue_resolved(owner.get("source_dialogue_model"),owner)
	if active_section=="enhance" and is_instance_valid(enhancement_forge) and enhancement_forge.is_visible_in_tree():_bind_original_enhance_action(enhancement_forge)
	if active_section=="quests" and is_instance_valid(quest_view) and quest_view.is_visible_in_tree():original_main_ui_status["quest_controls"]=original_main_ui_controller.bind_quest_controls(quest_view)
	return {"ok":true,"main_ui_bound":true,"player_values_pending":_player_values.is_empty(),"world_map_registration":map_registration,"npc_portrait_registration":npc_portrait_registration,"system_message":system_message,"complete_screen_contract":false,"game_state_written":false}

func bind_original_ui_runtime(runtime: Object, source_pack: RefCounted) -> Dictionary:
	if not is_instance_valid(original_ui_runtime_presenter):
		original_ui_runtime_presenter=preload("res://scripts/ui/original_ui/source_runtime_presenter.gd").new()
		original_ui_runtime_presenter.name="OriginalUISourceRuntime"
		add_child(original_ui_runtime_presenter)
	return original_ui_runtime_presenter.attach(runtime,source_pack)

func register_original_ui_content(section: String, focus_kind: String, member: String, source_sha256: String, mount: Node2D, binding_factory: Callable) -> Dictionary:
	if not is_instance_valid(original_ui_runtime_presenter):return {"ok":false,"code":"source_runtime_not_bound"}
	return original_ui_runtime_presenter.register_content(section,focus_kind,member,source_sha256,mount,binding_factory)

func register_original_event_content(kind: String, mount: Node2D, remaining_factory: Callable) -> Dictionary:
	if not is_instance_valid(original_ui_runtime_presenter):return {"ok":false,"code":"source_runtime_not_bound"}
	return original_ui_runtime_presenter.register_event_content(kind,mount,remaining_factory)

func close_original_ui_content() -> Dictionary:
	if not is_instance_valid(original_ui_runtime_presenter):return {"ok":true,"closed":true}
	return original_ui_runtime_presenter.close_content()

func mount_original_ui_menu(button_id: int, mount: Node2D) -> Dictionary:
	if not is_instance_valid(original_ui_runtime_presenter):return {"ok":false,"code":"source_runtime_not_bound"}
	return original_ui_runtime_presenter.mount_menu(button_id,mount)

var original_equipment_ui_adapter: Node

func bind_original_equipment_callbacks(preview_handler: Callable, commit_handler: Callable) -> Dictionary:
	if not preview_handler.is_valid() or not commit_handler.is_valid():return {"ok":false,"code":"source_equipment_handlers_unavailable"}
	if is_instance_valid(original_equipment_ui_adapter):
		original_equipment_ui_adapter.cancel()
		original_equipment_ui_adapter.queue_free()
	original_equipment_ui_adapter=preload("res://scripts/ui/original_ui/source_equipment_adapter.gd").new()
	original_equipment_ui_adapter.name="OriginalEquipmentSourceCallbacks"
	add_child(original_equipment_ui_adapter)
	original_equipment_ui_adapter.preview_requested.connect(preview_handler)
	original_equipment_ui_adapter.commit_requested.connect(commit_handler)
	return {"ok":true,"adapter":original_equipment_ui_adapter,"transaction_performed":false}

func present_original_alchemy(source_pack: RefCounted, mount: Node2D, remaining_bindings: Dictionary, selected_action: Dictionary) -> Dictionary:
	# PR265's existing host has already attached its preview/commit handlers.
	# Mount the actual source root and connect those handlers' endpoint, rather
	# than instantiating the old generic equipment form in this game path.
	if not is_instance_valid(original_equipment_ui_adapter):return {"ok":false,"code":"source_equipment_handlers_unavailable"}
	if not is_instance_valid(mount) or not mount.is_inside_tree():return {"ok":false,"code":"source_mount_unavailable"}
	if selected_action.get("kind")!="alchemy":return {"ok":false,"code":"source_operation_mismatch"}
	var source_bindings: Dictionary=preload("res://scripts/ui/original_ui/source_alchemy_bindings.gd").build(source_pack,original_equipment_ui_adapter,remaining_bindings)
	if not source_bindings.get("ok",false):return source_bindings
	var source_scene=preload("res://scripts/ui/original_ui/sprite_scene.gd").new()
	var configured: Dictionary=source_scene.configure(source_pack,source_bindings.member,false,source_bindings.bindings)
	if not configured.get("ok",false):
		source_scene.free()
		return configured
	# Preserve the previous presentation until the full new source contract
	# is accepted. Opening/replacing it performs no equipment transaction.
	original_equipment_ui_adapter.close()
	original_equipment_ui_adapter.select_action(selected_action)
	mount.add_child(source_scene)
	var bound: Dictionary=original_equipment_ui_adapter.bind_source_scene(source_scene)
	if not bound.get("ok",false):
		source_scene.visible=false
		source_scene.process_mode=Node.PROCESS_MODE_DISABLED
		source_scene.queue_free()
		return bound
	return {"ok":true,"source":source_bindings.member,"scene":source_scene,"adapter":original_equipment_ui_adapter,"transaction_performed":false}
