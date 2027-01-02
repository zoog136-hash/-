extends Node
## Existing game's update_player -> original main HUD components. This node
## adds no gameplay logic or artwork. Component positions are read from the
## supplied MainScene, not from renewal_theme/reference_layout coordinates.
const PackVersion=preload("res://scripts/ui/original_ui/source_ui_pack_version.gd")
const FRAME_HITCH = preload("res://scripts/boot/frame_hitch_log.gd")
const INPUT_SPAN=preload("res://scripts/boot/input_span.gd")
const Scene=preload("res://scripts/ui/original_ui/sprite_scene.gd")
const Vitals=preload("res://scripts/ui/original_ui/source_main_vitals_bindings.gd")
const Combat=preload("res://scripts/ui/original_ui/source_main_combat_bindings.gd")
const MainMenu=preload("res://scripts/ui/original_ui/source_main_menu_bindings.gd")
const Wallet=preload("res://scripts/ui/original_ui/source_main_wallet_bindings.gd")
const Blessing=preload("res://scripts/ui/original_ui/source_main_blessing_bindings.gd")
const DungeonControls=preload("res://scripts/ui/original_ui/source_main_dungeon_controls.gd")
const WorkspaceControls=preload("res://scripts/ui/original_ui/source_main_workspace_controls.gd")
const MainMap=preload("res://scripts/ui/original_ui/source_main_map_bindings.gd")
const Target=preload("res://scripts/ui/original_ui/source_main_target_bindings.gd")
const WorldMap=preload("res://scripts/ui/original_ui/source_main_world_map.gd")
const InventoryView=preload("res://scripts/ui/original_ui/source_main_inventory_view.gd")
const InventoryImages=preload("res://scripts/ui/original_ui/source_main_inventory_images.gd")
const QuickslotView=preload("res://scripts/ui/original_ui/source_main_quickslot_view.gd")
const QuickslotImages=preload("res://scripts/ui/original_ui/source_main_quickslot_images.gd")
const Alignment=preload("res://scripts/ui/original_ui/source_main_alignment.gd")
const PrimaryStats=preload("res://scripts/ui/original_ui/source_main_primary_stats.gd")
const SourceButton=preload("res://scripts/ui/original_ui/source_button.gd")
const ButtonRouter=preload("res://scripts/ui/original_ui/source_button_router.gd")
const AutoMessage=preload("res://scripts/ui/original_ui/source_main_auto_message_bindings.gd")
const CharacterView=preload("res://scripts/ui/original_ui/source_main_character_view.gd")
const NpcDialogueView=preload("res://scripts/ui/original_ui/source_main_npc_dialogue_view.gd")
const SystemMessage=preload("res://scripts/ui/original_ui/source_main_system_message_bindings.gd")
const InventoryNameView=preload("res://scripts/ui/original_ui/source_main_inventory_name_view.gd")
const EnhanceAction=preload("res://scripts/ui/original_ui/source_main_enhance_action.gd")
const QuestControls=preload("res://scripts/ui/original_ui/source_main_quest_controls.gd")
const QUEST_WINDOW_SCRIPT := "res://scripts/ui/original_ui/source_main_quest_window.gd"
const SHOP_WINDOW_SCRIPT := "res://scripts/ui/original_ui/source_main_shop_window.gd"
const CHANGE_WINDOW_SCRIPT := "res://scripts/ui/original_ui/source_main_change_window.gd"
const InventoryLockView=preload("res://scripts/ui/original_ui/source_main_inventory_lock_view.gd")
const JoystickView=preload("res://scripts/ui/original_ui/source_main_joystick_view.gd")
const LOG_BASE_META="source_joystick_log_base"
## Above the original windows (150-170) and popups.
const SYSTEM_MESSAGE_Z: int=180
signal world_image_clicked(payload: Dictionary)
signal inventory_return_to_current_requested(reason: Dictionary)
signal inventory_closed
const BuffStrip=preload("res://scripts/ui/original_ui/source_main_buff_strip.gd")
const DeathAlarm=preload("res://scripts/ui/original_ui/source_main_death_alarm.gd")
const MAIN="UI/MainScene.csb"
const MAIN_SHA="80c174a87caf5cfbf910336b64616334ac560ed477f7a663aec58ada70d4285f"
const EXP_PROJECT=23080
const HEADER="UI/HUDScene.csb"
const HEADER_SHA="969fbd4afc2897f7f6f19dc19abafc5960fb982abb4d24c7aa5c0576e8e16b09"
const HEADER_PROJECT=1800
# The UI49 first-paint trace identifies Common2 and Shop as the shared menu
# pages and SkillTree as the slowest guardian page. They fit the existing
# decoded-page cache, with no prepared textures or private files in the game.
const FULL_MENU_WARM_PAGES: Array[String] = [
	"UI/UI_Resource/Atlas_Common2.png",
	"UI/UI_Resource/Atlas_Shop.png",
	"UI/UI_Resource/Atlas_SkillTree.png",
]
## Scene members the growth windows reached from the full menu mount on
## their first open: 문양 (its first page, 에바), 수호성 and its card choice.
const GROWTH_WINDOW_WARM_MEMBERS: Array[String] = [
	"UI/Symbol/Symbol_All.csb",
	"UI/Symbol/Symbol_Tap_Eva.csb",
	"UI/Symbol/Symbol_Eva.csb",
	"UI/Symbol/Symbol_Eva_Enchant_Parts.csb",
	"UI/Symbol/Symbol_Eva_Enchant_Parts_Dot.csb",
	"UI/Symbol/Symbol_Percent.csb",
	"UI/Symbol/Symbol_Grade.csb",
	"UI/Symbol/Symbol_Listview_Buff.csb",
	"UI/Symbol/Symbol_List_Buff.csb",
	"UI/SkillTree/SkillTree_All.csb",
	"UI/SkillTree/SkillTree_Icon_Skill.csb",
	"UI/SkillTree/SkillTree_Icon_Bonus.csb",
	"UI/SkillTree/SkillTree_Icon_Line.csb",
	"UI/SkillTree/SkillTree_Text_02.csb",
	"UI/SkillTree/SkillTree_Text_Buff01.csb",
	"UI/SkillTree/SkillTree_Popup_SkillInfo.csb",
	"UI/SkillTreeRandomOpenScene.csb",
	"UI/SkillTree/SkillTree_RandomOpen.csb",
	"UI/SkillTree/SkillTree_Card_Default.csb",
	"UI/SkillTree/SkillTree_Card_Result.csb",
]
const WINDOW_PREWARM=preload("res://scripts/ui/original_ui/source_window_prewarm.gd")
const CRAFT_ORDER_WARM=preload("res://scripts/crafting/craft_order_warm.gd")
const WINDOW_SCRIPT_WARM=preload("res://scripts/ui/original_ui/source_window_script_warm.gd")
var _pack: RefCounted
var _hud: WeakRef
var _canvas: WeakRef
var _coordinates: Node2D
var _exp_scene: Node2D
var _char_scene: Node2D
var _exp_value: int=0
var _exp_need: int=0
var _has_player_values: bool=false
var _exp_mount_attempted: bool=false
var _restore_legacy: bool=true
var _design_size: Vector2
var last_result: Dictionary={}
var _char_values: Dictionary={}
var _char_result: Dictionary={}
var _char_mount_attempted: bool=false
var _combat: RefCounted
var _combat_scene: Node2D
var _menu: RefCounted
var _menu_scene: Node2D
var _combat_result: Dictionary={}
var _menu_result: Dictionary={}
var _core_attempted: bool=false
var _combat_availability: Dictionary={}
var _legacy_combat: Dictionary={}
var _legacy_shortcuts: Dictionary={}
var _wallet_scene: Node2D
var _wallet_result: Dictionary={}
var _wallet_mount_attempted: bool=false
var _blessing_scene: Node2D
var _blessing_result: Dictionary={}
var _blessing_icons: Dictionary={}
var _blessing_model: Dictionary={}
var _blessing_mount_attempted: bool=false
var _blessing_info_in_scope: bool=false
var _legacy_blessing: Array[Dictionary]=[]
var _potion_slot: RefCounted
var _dungeon_controls: RefCounted
var _workspace_controls: RefCounted
var _gold: int=0
var _balances: Dictionary={}
var _map_bindings: RefCounted
var _map_name_scene: Node2D
var _map_name_result: Dictionary={}
var _map_name_mount_attempted: bool=false
var _legacy_map_name: WeakRef
var _legacy_map_name_visible: bool=false
var _target_scene: Node2D
var _target_result: Dictionary={}
var _target_model: Dictionary={}
var _target_mount_attempted: bool=false
var _combat_owns_pickup: bool=false
var _world_map: Node
var _inventory_view: RefCounted
var _inventory_result: Dictionary={}
var _inventory_signature: int=0
var _inventory_structure_signature: int=0
# Currency and slot count do not change the owner's physical row model. Keep
# selection/layout/equipment invalidation separate from header-only polling.
var _inventory_rows_signature: int=0
var _quickslot_view: RefCounted
var _quickslot_result: Dictionary={}
var _legacy_quickslots: Array[Dictionary]=[]
var _icons_refresh_pending: bool=false
var _primary_stats_scene: Node2D
var _primary_stats_result: Dictionary={}
var _primary_stats_model: Dictionary={}
var _primary_stats_attempted: bool=false
## The player's alignment beside the attack value (null: not mounted yet).
var _alignment: RefCounted
var _native_buttons: RefCounted
var _auto_message: RefCounted
var _auto_message_scene: Node2D
var _auto_message_result: Dictionary={}
var _auto_message_model: Dictionary={}
var _character_view: RefCounted
var _character_result: Dictionary={}
var _npc_dialogue_view: RefCounted
var _npc_dialogue_result: Dictionary={}
var _system_message_priority: int=0
var _system_message_rendered_priority: int=0
var _system_message_routing: Dictionary={}
var _system_message_scene: Node2D
var _system_message_home: Vector2=Vector2.ZERO
const ENCHANT_MESSAGE_DROP: float=84.0
var _collection_notice: Node2D
var _system_message_result: Dictionary={}
var _system_message_model: Dictionary={}
var _legacy_message: WeakRef
var _legacy_message_visible: bool=false
var _inventory_name_view: RefCounted
var _inventory_name_result: Dictionary={}
var _enhance_action: RefCounted
var _enhance_action_result: Dictionary={}
var _enhance_owner: WeakRef
var _enhance_listing: WeakRef
var _quest_controls: RefCounted
var _quest_window: RefCounted
var _shop_window: RefCounted
var _change_window: RefCounted
var _unavailable_workspace_windows: Dictionary[String, bool] = {}
var _quest_controls_result: Dictionary={}
var _quest_owner: WeakRef
var _inventory_lock_view: RefCounted
var _inventory_lock_result: Dictionary={}
var _joystick_view: RefCounted
var _joystick_result: Dictionary={}
# Existing TWILIGHT chrome that an accepted original component replaces:
# {"control":WeakRef,"owner":String,"property":"visible"|"self_alpha","value":Variant}
var _legacy_chrome: Array[Dictionary]=[]

func map_loading_art_pack() -> RefCounted:
	return _pack

func warm_full_menu_pages() -> void:
	if _pack!=null and _pack.manifest_sha256==PackVersion.EXPECTED_SHA256 and _pack.has_method("warm_menu_pages"):
		_pack.warm_menu_pages(FULL_MENU_WARM_PAGES)
		# The menu leads to the 문양 / 수호성 windows: their frame textures are
		# prepared in idle frames so the first open does not decode pages.
		WINDOW_PREWARM.warm(_pack,GROWTH_WINDOW_WARM_MEMBERS)
		# Their scripts are read on a worker for the same reason; load() in
		# _configure_feature_window then finds them (or joins the worker).
		for key: String in ["emblems","guardians"]:
			var path: String=FEATURE_WINDOW_PATHS[key]
			if not _feature_windows.has(key) and not ResourceLoader.has_cached(path) and ResourceLoader.load_threaded_get_status(path)==ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:ResourceLoader.load_threaded_request(path)
	# So does 제작: the definitions its order reads are bound over the next frames.
	var hud: Node=_hud.get_ref() if _hud!=null else null
	if hud!=null:CRAFT_ORDER_WARM.start(hud.get_parent())

func configure(pack: RefCounted, hud: Node, canvas: Control) -> Dictionary:
	if pack==null or not is_instance_valid(hud) or not is_instance_valid(canvas):return _fail("source_main_host_unavailable")
	var parent: Dictionary=pack.layout_source(MAIN) if pack.has_method("layout_source") else {}
	if parent.is_empty():parent=pack.scene(MAIN)
	if pack.manifest.get("files",{}).get(MAIN,{}).get("sha256","")!=MAIN_SHA or parent.get("_source_sha256")!=MAIN_SHA:return _fail("source_main_parent_identity_mismatch")
	var root: Dictionary=parent.get("nodeTree",{}).get("options",{})
	var size_value: Variant=root.get("size")
	if not size_value is Array or size_value.size()!=2:return _fail("source_main_design_size_missing")
	_design_size=Vector2(float(size_value[0]),float(size_value[1]))
	if not _design_size.is_finite() or _design_size.x<=0 or _design_size.y<=0:return _fail("source_main_design_size_invalid")
	_pack=pack
	_icon_slot_contracts.clear()
	_hud=weakref(hud)
	_canvas=weakref(canvas)
	_capture_existing_controls(hud)
	var message: Variant=hud.get("message_label")
	if message is Label and is_instance_valid(message):
		_legacy_message=weakref(message)
		var previous: Variant=hud.get("original_main_ui_controller")
		_legacy_message_visible=previous.source_message_label_availability() if is_instance_valid(previous) and previous.has_method("source_message_label_availability") else message.visible
	var map_label: Variant=hud.get("v20_map_name")
	if map_label is CanvasItem and is_instance_valid(map_label):
		var label_parent: Node=map_label.get_parent()
		if label_parent is CanvasItem:
			_legacy_map_name=weakref(label_parent)
			var previous: Variant=hud.get("original_main_ui_controller")
			_legacy_map_name_visible=previous.source_map_label_availability() if is_instance_valid(previous) and previous.has_method("source_map_label_availability") else label_parent.visible
	_coordinates=Node2D.new()
	_coordinates.name="OriginalMainSourceCoordinates"
	_coordinates.z_index=35
	# Original windows play their opening clips (Inventory_All_On) even while
	# the world is held (map pack rejected, field disabled): a window left on
	# its clip's first frame (alpha 0) looked like the bag never opened.
	_coordinates.process_mode=Node.PROCESS_MODE_ALWAYS
	canvas.add_child(_coordinates)
	var input_sync:=ChromeInputSync.new()
	input_sync.name="ChromeInputSync"
	input_sync.controller=weakref(self)
	_coordinates.add_child(input_sync)
	canvas.resized.connect(_fit_source_coordinates)
	_fit_source_coordinates()
	_native_buttons=ButtonRouter.new()
	_open_joystick(hud)
	for spec: Dictionary in WorkspaceControls.SPECS.values():
		if pack.manifest.get("scenes",{}).has(spec.member):
			_workspace_controls=WorkspaceControls.new()
			_workspace_controls.configure(pack,hud)
			break
	if pack.manifest.get("scenes",{}).has(DungeonControls.MEMBER):
		_dungeon_controls=DungeonControls.new()
		_dungeon_controls.configure(pack,hud)
	if not get_window().focus_exited.is_connected(_cancel_native_buttons):get_window().focus_exited.connect(_cancel_native_buttons)
	if pack.manifest.get("scenes",{}).has(QuickslotView.ROOT):
		var candidate=QuickslotView.new()
		_quickslot_result=candidate.configure(pack,hud,Callable(self,"_quickslot_original_image"))
		if _quickslot_result.get("ok",false):_quickslot_view=candidate
	_inventory_configure_problem={"ok":false,"code":"source_inventory_original_pack_scope_unavailable","member":InventoryView.PARENT}
	if pack.manifest.get("scenes",{}).has(InventoryView.PARENT):
		var candidate=InventoryView.new()
		_inventory_result=candidate.configure(pack,hud,Callable(self,"_inventory_original_image"))
		if not _inventory_result.get("ok",false):
			_inventory_configure_problem={"ok":false,"code":str(_inventory_result.get("code",_inventory_result.get("error","source_inventory_view_configure_failed")))}
			print("ORIGINAL_UI_INVENTORY_CONFIGURE ",JSON.stringify(_inventory_configure_problem))
		if _inventory_result.get("ok",false):
			_inventory_configure_problem={}
			_inventory_view=candidate
			candidate.return_to_current_requested.connect(_inventory_view_fallback)
			candidate.closed.connect(_inventory_view_closed)
			candidate.selection_refreshed.connect(_inventory_selection_refreshed)
	if pack.manifest.get("scenes",{}).has("UI/ToolTip/ToolTip_HudType_Right.csb"):
		var bag: Variant=hud.get("lineage_inventory_ui")
		if bag is Control and is_instance_valid(bag):
			var candidate=InventoryNameView.new()
			_inventory_name_result=candidate.configure(pack,bag)
			if _inventory_name_result.get("ok",false):_inventory_name_view=candidate
			var lock_view=InventoryLockView.new()
			_inventory_lock_result=lock_view.configure(pack,bag)
			if _inventory_lock_result.get("ok",false):_inventory_lock_view=lock_view
	if pack.manifest.get("scenes",{}).has(CharacterView.ALL):
		var candidate=CharacterView.new()
		_character_result=candidate.configure(pack,hud,Callable(self,"_equipment_original_image"))
		if _character_result.get("ok",false):
			_character_view=candidate
			candidate.closed.connect(func() -> void:
				if hud.has_method("_close_workspace"):hud.call("_close_workspace"))
			candidate.return_to_equipment_requested.connect(func() -> void:
				var side: Variant=hud.get("lineage_side_ui")
				if is_instance_valid(side):side.call("_show_equipment_page")
				hud.call("open_character"))
	if pack.manifest.get("scenes",{}).has("UI/NpcDialogue/NpcDialogue_All.csb"):
		_npc_dialogue_view=NpcDialogueView.new()
		_npc_dialogue_view.configure(pack)
		_npc_dialogue_view.closed.connect(func() -> void:
			if hud.has_method("_close_workspace"):hud.call("_close_workspace"))
	var pad_scope: Variant=pack.manifest.get("node_scopes",{}).get(Combat.PAD)
	var has_pickup: bool=pack.manifest.get("scenes",{}).has(Combat.PAD) and (not pad_scope is Array or pad_scope.has(Combat.PICKUP_GROUP))
	set_process(pack.manifest.get("scenes",{}).has(Target.MEMBER) or has_pickup or _inventory_view!=null or pack.manifest.get("scenes",{}).has(AutoMessage.MEMBER) or pack.manifest.get("scenes",{}).has(Blessing.MEMBER) or _dungeon_controls!=null or _workspace_controls!=null or pack.manifest.get("files",{}).has(SystemMessage.PARENT_MEMBER) or _joystick_view!=null)
	# An old UI add-on still plays (windows it lacks keep their fallback);
	# the player is told once to reinstall it.
	var pack_info: Dictionary=PackVersion.describe(str(pack.get("manifest_sha256")),pack.get("manifest").get("scenes",{}) if pack.get("manifest") is Dictionary else null)
	if pack_info.outdated and hud.is_inside_tree():
		# The SceneTree timer outlives the HUD; hold it weakly so a HUD freed
		# within 3 s is not captured ("Lambda capture at index 0 was freed").
		var hud_ref: WeakRef=weakref(hud)
		hud.get_tree().create_timer(3.0).timeout.connect(func() -> void:
			var live: Variant=hud_ref.get_ref()
			if live!=null and is_instance_valid(live):_warn_outdated_pack(live,pack_info))
	return {"ok":true,"source_design_size":_design_size,"game_state_written":false,"complete_screen_contract":false}

## The bound HUD asks once for a reinstall of an outdated UI pack.
static func _warn_outdated_pack(hud: Node, pack_info: Dictionary) -> void:
	PackVersion.warn_once(hud,pack_info)

## Two quick taps skip a running result presentation (presentation_skip.gd).
const DoubleTap=preload("res://scripts/ui/presentation_skip.gd")
var _double_tap: RefCounted

## The result screens lie over the windows that opened them.
func _presenting_windows() -> Array:
	return _feature_windows.values()+[_orim_result_window,_orim_skill_window,_enchant_window,_refine_window,_production_window,_domination_window]

## False when a window, popup, keypad or question lies over `scene`: among the
## original windows any that takes touches, elsewhere (HUD overlays, other
## layers) one that takes them at `point`.
func _lies_on_top(scene: Node, point: Vector2) -> bool:
	var hud: Node=_hud.get_ref() if _hud!=null else null
	if hud==null or not hud.is_inside_tree() or hud.get_node_or_null("Root/TwilightConfirmation")!=null:return false
	var node: Node=scene
	# The depth `scene` is drawn at, among the siblings of each ancestor: a
	# window lies over the 이동 pad although their layer lies under it.
	var depth: int=0
	while node!=null and node!=hud and node.get_parent()!=null:
		var parent: Node=node.get_parent()
		if node is CanvasItem:depth+=node.z_index
		for other: Node in parent.get_children():
			if other==node or _passing_notice(other) or not other is CanvasItem or not node is CanvasItem or not other.is_visible_in_tree():continue
			if not _drawn_over(other,depth,node.get_index()):continue
			if _takes_touches(other) if parent==_coordinates else _window_covers_point(other,point):return false
		node=parent
	var layer: int=hud.layer if hud is CanvasLayer else 0
	for host: Node in [hud.get_parent(),hud.get_tree().root]:
		for other: Node in host.get_children() if host!=null else []:
			if other is CanvasLayer and other!=hud and other.visible and other.layer>=layer and _window_covers_point(other,point):return false
	return true

## Whether `other` is drawn over a sibling at depth `z` and tree place `index`.
static func _drawn_over(other: CanvasItem, z: int, index: int) -> bool:
	return other.z_index>z or (other.z_index==z and other.get_index()>index)

static func _takes_touches(node: Node) -> bool:
	if node.is_queued_for_deletion() or node is Viewport or (node is CanvasItem and not node.is_visible_in_tree()):return false
	if node is Control and node.mouse_filter==Control.MOUSE_FILTER_STOP:return true
	return node.get_children().any(_takes_touches)

## Finger events only; what a button then runs is "input.button.<owner>.<method>".
func _input(event: InputEvent) -> void:
	if not event is InputEventScreenTouch and not event is InputEventScreenDrag:return
	var started: int=FRAME_HITCH.now()
	_route_touch(event)
	INPUT_SPAN.detail("input.hud_touch",started)

func _route_touch(event: InputEvent) -> void:
	if _native_buttons==null or (not event is InputEventScreenTouch and not event is InputEventScreenDrag):return
	var hud: Node=_hud.get_ref() if _hud!=null else null
	if hud==null or not is_instance_valid(_coordinates):return
	if _double_tap==null:_double_tap=DoubleTap.new(_presenting_windows,_lies_on_top)
	if _double_tap.tap(event,hud):
		_cancel_native_buttons()
		get_viewport().set_input_as_handled()
		return
	if character_is_open() and _character_view.personal_page!=null and is_instance_valid(_character_view.personal_page.popup):
		var page:RefCounted=_character_view.personal_page
		var modal_buttons:Array=[]
		_collect_native_buttons(page.popup,modal_buttons)
		var handled:Dictionary=_native_buttons.route(event,event.position,modal_buttons)
		if not handled.get("handled",false) and event is InputEventScreenTouch and event.pressed and not event.canceled and is_instance_valid(page.editor):
			var field:Control=page.editor
			if Rect2(Vector2.ZERO,field.size).has_point(field.get_global_transform_with_canvas().affine_inverse()*event.position):
				field.grab_focus()
				return
		get_viewport().set_input_as_handled()
		return
	if event is InputEventScreenTouch:
		if event.pressed and not event.canceled:
			_sync_chrome_input_block(hud,event.position)
		elif _captured_chrome_button(event.index) and _chrome_cover_at(hud,event.position):
			# The press started on an exposed part of the HUD. Its release over
			# a window belongs to the same gesture and must not activate either.
			_cancel_native_buttons()
			get_viewport().set_input_as_handled()
			return
	# A visible CanvasLayer reveal handles its own touch buttons. Native
	# result windows use a hidden guard and still route through this scene.
	var reveal: Variant=hud.get("card_reveal_stage")
	# A reveal freed without emitting `finished` (its layer removed) stays in
	# the HUD property; `is` on a freed instance is a script error.
	if is_instance_valid(reveal) and reveal is Control and reveal.is_visible_in_tree():
		_cancel_native_buttons()
		return
	# The reward selector is modal even when the bag remains visible behind
	# it. Route its rows, Cancel, and Confirm before the normal bag/chrome.
	# Its own quantity keypad (직접입력) lies over it and takes the touches below.
	if feature_window_is_open("reward_select") and not drop_confirm_is_open():
		var reward_buttons: Array=[]
		var chooser: RefCounted=feature_window("reward_select")
		if item_tooltip_is_open() and _item_tooltip.blocks_point(event.position):
			_collect_native_buttons(_item_tooltip.get("_scene"),reward_buttons)
		else:
			_collect_native_buttons(chooser.input_scene(),reward_buttons)
			chooser.append_row_buttons(reward_buttons)
		_native_buttons.route(event,event.position,reward_buttons)
		get_viewport().set_input_as_handled()
		return
	if death_popup_is_open():
		var death_modal: Array=[]
		_collect_native_buttons(_death_popup.scene(),death_modal)
		_native_buttons.route(event,event.position,death_modal)
		get_viewport().set_input_as_handled()
		return
	if drop_confirm_is_open():
		var modal: Array=[]
		_collect_native_buttons(_drop_popup.get("_scene"),modal)
		_native_buttons.route(event,event.position,modal)
		get_viewport().set_input_as_handled()
		return
	if dissolve_confirm_is_open():
		var modal: Array=[]
		_collect_native_buttons(_dissolve_popup.get("_scene"),modal)
		_native_buttons.route(event,event.position,modal)
		get_viewport().set_input_as_handled()
		return
	if acquisition_is_open():
		var modal: Array=[]
		_collect_native_buttons(_acquisition_popup.get("_scene"),modal)
		if _native_buttons.route(event,event.position,modal).get("handled",false):
			get_viewport().set_input_as_handled()
		# The popup's GUI handles list drags and taps outside its panel.
		return
	var probability: Node2D=_probability_scene()
	if probability!=null:
		var modal: Array=[]
		_collect_native_buttons(probability,modal)
		if _native_buttons.route(event,event.position,modal).get("handled",false):
			get_viewport().set_input_as_handled()
		# The popup's own GUI areas scroll its list and stop every other press.
		return
	if _refine_window!=null and _refine_window.chaos!=null:
		if hud.get_node_or_null("Root/TwilightConfirmation")!=null:
			_cancel_native_buttons()
			return
		var chooser: RefCounted=_refine_window.chaos
		if chooser.gesture(event):
			_cancel_native_buttons()
		else:
			var active: Array=[]
			_collect_native_buttons(chooser.input_scene(),active)
			_native_buttons.route(event,event.position,active)
		get_viewport().set_input_as_handled()
		return
	var refine_modal: Node2D=_refine_window.modal_input_scene() if _refine_window!=null else null
	if refine_modal!=null:
		var modal: Array=[]
		_collect_native_buttons(refine_modal,modal)
		_native_buttons.route(event,event.position,modal)
		get_viewport().set_input_as_handled()
		return
	if clan_window_is_open():
		# The name field may still have focus when the player presses Create.
		# Only this modal's buttons may bypass that editor's keyboard guard.
		var editor: Control = _clan_window.get("_name_editor")
		if hud.get("class_picker_initial")==true or hud.call("blocks_keyboard_input_except_source_editor",editor):
			_cancel_native_buttons()
			return
		var clan_buttons: Array = []
		_collect_native_buttons(_clan_window.get("_scene"),clan_buttons)
		if _native_buttons.route(event,event.position,clan_buttons).get("handled",false):
			get_viewport().set_input_as_handled()
		return
	# The map has its own original-row/scroll input controller. Existing
	# modal/keyboard guards and PointerTransfer capture retain precedence.
	var production_search: bool=_production_window!=null and _production_window.search_is_open()
	var crafting_search: bool=production_search or (_workspace_controls!=null and _workspace_controls.search_is_open())
	var item_book: RefCounted=feature_window("item_book")
	var item_book_search: bool=item_book!=null and item_book.search_is_open()
	var collection: RefCounted=feature_window("card_collection")
	var collection_search: bool=collection!=null and collection.search_is_open()
	if inventory_search_is_open() or crafting_search or item_book_search or collection_search:
		for property: String in ["detail_window","companion_window","workspace"]:
			if (crafting_search or item_book_search or collection_search) and property=="workspace":continue
			var overlay: Variant=hud.get(property)
			if overlay is Control and overlay.is_visible_in_tree() and Rect2(Vector2.ZERO,overlay.size).has_point(overlay.get_global_transform_with_canvas().affine_inverse()*event.position):
				_cancel_native_buttons()
				return
		var search_owner: RefCounted=_inventory_view
		if production_search:search_owner=_production_window
		elif crafting_search:search_owner=_workspace_controls
		elif item_book_search:search_owner=item_book
		elif collection_search:search_owner=collection
		var search: Dictionary=search_owner.search_presentation()
		var editor: Variant=search.get("editor")
		var blocked: bool=not editor is Control or hud.get("class_picker_initial")==true or hud.call("blocks_keyboard_input_except_source_editor",editor)
		if blocked:
			_cancel_native_buttons()
			return
		var buttons: Array=[]
		if is_instance_valid(search.get("scene")):_collect_native_buttons(search.scene,buttons)
		var routed: Dictionary=_native_buttons.route(event,event.position,buttons)
		if not routed.get("handled",false) and event is InputEventScreenTouch and event.pressed and not event.canceled:
			search_owner.focus_search_at(event.position)
		# The source popup owns this gesture; it cannot reach a slot/world.
		get_viewport().set_input_as_handled()
		return
	var focused: Control=get_viewport().gui_get_focus_owner()
	if (focused is LineEdit or focused is TextEdit) and not world_map_is_open() and hud.get("class_picker_initial")!=true:
		var options: RefCounted = feature_window("options")
		if options != null and options.coupon_editor() == focused and not hud.call("blocks_keyboard_input_except_source_editor", focused):
			# Confirm, close and tabs remain touchable while the coupon has
			# focus. Leave touches on the editor itself for normal GUI input.
			var option_buttons: Array = []
			_collect_native_buttons(options.get("_scene"), option_buttons)
			if _native_buttons.route(event, event.position, option_buttons).get("handled", false):
				get_viewport().set_input_as_handled()
			return
		# A current workspace filter may keep keyboard focus while its source
		# buttons are touched. Keep the other modal and pointer guards.
		var workspace: Variant=hud.get("workspace")
		if workspace is Control and workspace.is_visible_in_tree() and workspace.is_ancestor_of(focused) and not hud.call("blocks_keyboard_input_except_source_editor",focused):
			var obscured: bool=false
			for property: String in ["detail_window","companion_window"]:
				var overlay: Variant=hud.get(property)
				if overlay is Control and overlay.is_visible_in_tree() and Rect2(Vector2.ZERO,overlay.size).has_point(overlay.get_global_transform_with_canvas().affine_inverse()*event.position):obscured=true
			if not obscured and _route_workspace_source_actions(event,event.position):return
	if (world_map_is_open() and not _teleport_over_world_map) or hud.get("class_picker_initial")==true or (hud.has_method("blocks_keyboard_input") and hud.call("blocks_keyboard_input")):
		_cancel_native_buttons()
		return
	if feature_window_is_open("emblems") and feature_window("emblems").handle_reveal_input(event):
		get_viewport().set_input_as_handled()
		return
	if feature_window_is_open("guardian_find"):
		var find_window: RefCounted=feature_window("guardian_find")
		if find_window.stage=="pick":
			var cards: Array=[]
			_collect_native_buttons(find_window.get("_scene"),cards)
			if _native_buttons.route(event,event.position,cards).get("handled",false):get_viewport().set_input_as_handled()
		# The modal controls handle empty areas and the result's tap to close.
		return
	var candidates: Array=[]
	var point: Vector2=event.position
	for property: String in ["detail_window","companion_window","workspace"]:
		var overlay: Variant=hud.get(property)
		if overlay is Control and overlay.is_visible_in_tree() and Rect2(Vector2.ZERO,overlay.size).has_point(overlay.get_global_transform_with_canvas().affine_inverse()*point):
			if property=="workspace" and _route_workspace_source_actions(event,point):return
			_cancel_native_buttons()
			return
	var character_inside: bool=character_blocks_point(point)
	if character_is_open() and not npc_dialogue_is_open() and not item_tooltip_is_open() and _character_view.route_equipment_page(event,character_inside):
		_cancel_native_buttons()
		get_viewport().set_input_as_handled()
		return
	if npc_dialogue_is_open():
		var dialogue: Dictionary=_npc_dialogue_view.presentation()
		if is_instance_valid(dialogue.get("scene")):_collect_native_buttons(dialogue.scene,candidates)
	elif character_inside:
		var character: Dictionary=_character_view.presentation()
		if is_instance_valid(character.get("scene")):_collect_native_buttons(character.scene,candidates)
	elif item_tooltip_is_open() and _item_tooltip.blocks_point(point):
		_collect_native_buttons(_item_tooltip.get("_scene"),candidates)
	elif inventory_is_open() and inventory_blocks_point(point) and not inventory_covered_at(point):
		# Explicit single selected detail control; the normal Common_Slot
		# subtree remains outside this router and owned by PointerTransfer.
		var detail_button: Node=_inventory_view.detail_button_at(point)
		if detail_button!=null:candidates.append(detail_button)
		if _inventory_name_view!=null and _inventory_name_view.is_open():
			var name_hint: Dictionary=_inventory_name_view.presentation()
			if is_instance_valid(name_hint.get("scene")):_collect_native_buttons(name_hint.scene,candidates)
		var inventory: Dictionary=_inventory_view.presentation()
		if is_instance_valid(inventory.get("scene")):_collect_native_buttons(inventory.scene,candidates)
	elif _native_button_candidates_needed(event) and inventory_covered_at(point):
		# A window over the open bag: its buttons, never the bag's below it.
		_collect_window_buttons(point,candidates,_inventory_view.presentation().get("scene"))
	elif _native_button_candidates_needed(event):
		_collect_window_buttons(point,candidates)
	var tip: Variant=_item_tooltip.get("_scene") if item_tooltip_is_open() and _item_tooltip.member==_item_tooltip.MEMBER else null
	var tip_inside: bool=tip!=null and _item_tooltip.blocks_point(point)
	var routed: Dictionary=_native_buttons.route(event,point,candidates)
	# A routed button's touch ends here, so the popup's own outside-tap closer
	# never sees it: a quest tab left the reward popup over the new page. The
	# button acts first; a popup it closed or replaced itself is left alone.
	# (The bag's own detail, ToolTip_HudType_Right, follows the bag's rules.)
	if routed.get("activated",false) and tip!=null and not tip_inside and _item_tooltip.get("_scene")==tip:close_item_tooltip()
	var page_input: bool=not routed.get("handled",false) and character_is_open() and not npc_dialogue_is_open() and _character_view.route_nickname_page(event)
	if routed.get("handled",false) or page_input or character_inside or npc_dialogue_is_open():get_viewport().set_input_as_handled()

## Godot's GUI picking follows tree order. Mask chrome at a covered press
## point so the workspace or the original window above it can own that press.
const CHROME_Z_LIMIT: int=140
var _chrome_input_filters: Dictionary[Control,int]={}

## Runs before GUI mouse delivery, including while the world is held. The
## native touch router applies the same block before it picks a button.
class ChromeInputSync extends Node:
	var controller: WeakRef
	func _input(event: InputEvent) -> void:
		if not event is InputEventMouseButton or event.button_index!=MOUSE_BUTTON_LEFT or not event.pressed:return
		var owner: Object=controller.get_ref() if controller!=null else null
		if owner==null:return
		var hud: Variant=owner.get("_hud").get_ref() if owner.get("_hud")!=null else null
		if hud is Node:owner.call("_sync_chrome_input_block",hud,event.position)

func _sync_chrome_input_block(hud: Node, point: Vector2) -> void:
	_restore_chrome_input()
	if not _chrome_cover_at(hud,point):return
	for scene: Node in _coordinates.get_children():
		if _is_chrome_layer(scene):_block_chrome_areas_at(scene,point)
	if not _chrome_input_filters.is_empty():_restore_chrome_input.call_deferred()

func _restore_chrome_input() -> void:
	for area: Control in _chrome_input_filters:
		if is_instance_valid(area):area.mouse_filter=_chrome_input_filters[area]
	_chrome_input_filters.clear()

func _chrome_cover_at(hud: Node, point: Vector2) -> bool:
	for property: String in ["detail_window","companion_window","workspace"]:
		var overlay: Variant=hud.get(property)
		if overlay is Control and SourceButton._control_contains(overlay,point):return true
	return window_covers_point(point)

## True when an open original window lies over `point`: a pressed control or
## panel of it, or the full-screen background of a window that hides the field.
func window_covers_point(point: Vector2) -> bool:
	if not is_instance_valid(_coordinates):return false
	for scene: Node in _coordinates.get_children():
		if scene is CanvasItem and scene.z_as_relative and scene.z_index>=CHROME_Z_LIMIT and (_window_covers_point(scene,point) or _window_fills_screen_at(scene,point)):return true
	return false

## Full-screen original windows (상점, 변신, 문양, 거래소 ...) draw one picture
## over the whole design screen (Img_bg1, 1600x675). Their scenes declare no
## touch area there, so the empty parts let a press reach the hidden HUD.
func _window_fills_screen_at(node: Node, point: Vector2) -> bool:
	if node.is_queued_for_deletion() or node is Viewport or (node is CanvasItem and not node.is_visible_in_tree()):return false
	if node.has_meta("source_image"):
		var picture: Variant=node.get_meta("source_image")
		if is_instance_valid(picture) and picture is Control and picture.is_visible_in_tree():
			var shown: Rect2=picture.get_global_transform_with_canvas()*Rect2(Vector2.ZERO,picture.size)
			var screen: Vector2=(_coordinates.get_global_transform_with_canvas()*Rect2(Vector2.ZERO,_design_size)).size
			if shown.size.x>=screen.x-1.0 and shown.size.y>=screen.y-1.0 and shown.has_point(point):return true
	for child: Node in node.get_children():
		if _window_fills_screen_at(child,point):return true
	return false

static func _window_covers_point(node: Node, point: Vector2) -> bool:
	if node.is_queued_for_deletion() or node is Viewport or (node is CanvasItem and not node.is_visible_in_tree()):return false
	if node is Control and (node.mouse_filter==Control.MOUSE_FILTER_STOP or node.clip_contents):
		var inside: bool=SourceButton._control_contains(node,point)
		if inside and node.mouse_filter==Control.MOUSE_FILTER_STOP:return true
		if not inside and node.clip_contents:return false
	for child: Node in node.get_children():
		if _window_covers_point(child,point):return true
	return false

func _block_chrome_areas_at(node: Node, point: Vector2) -> void:
	if node.is_queued_for_deletion() or node is Viewport or (node is CanvasItem and not node.is_visible_in_tree()):return
	if node is Control and node.clip_contents and not SourceButton._control_contains(node,point):return
	var button: Variant=node.get_meta("source_button") if node.has_meta("source_button") else (node.get_meta("source_checkbox") if node.has_meta("source_checkbox") else null)
	if is_instance_valid(button):
		var area: Control=button.get("_input_area")
		if is_instance_valid(area) and area.mouse_filter!=Control.MOUSE_FILTER_IGNORE and SourceButton._control_contains(area,point):
			_chrome_input_filters[area]=area.mouse_filter
			area.mouse_filter=Control.MOUSE_FILTER_IGNORE
	for child: Node in node.get_children():_block_chrome_areas_at(child,point)

func _captured_chrome_button(touch_index: int) -> bool:
	var node: Node=_native_buttons.captured_button(touch_index)
	while is_instance_valid(node) and node!=_coordinates:
		if node.get_parent()==_coordinates:return _is_chrome_layer(node)
		node=node.get_parent()
	return false

static func _is_chrome_layer(node: Node) -> bool:
	return node is CanvasItem and node.z_as_relative and node.z_index<CHROME_Z_LIMIT

## Meta on an original Common_Slot root whose button the router may activate.
const SLOT_ROUTED_META="source_slot_routed"

static func _collect_native_buttons(node: Node, found: Array) -> void:
	if node is CanvasItem and not node.is_visible_in_tree():return
	if node.is_queued_for_deletion() or node.has_meta("source_asset_scene"):return
	var identity: Variant=node.get_meta("original_ui_source",{})
	# A window may hand a slot's own button to the router (SLOT_ROUTED_META on
	# the slot root, e.g. a NPC 상점 product slot that is no bag item).
	if identity is Dictionary and identity.get("scene") in ["UI/CommonUi/Common_Slot.csb","UI/MainFloating/Slot_Skill.csb"] and not node.has_meta(SLOT_ROUTED_META):return
	# Reverse source child order follows the current native presentation. The
	# original item/quickslot controls remain exclusively PointerTransfer's.
	var children: Array[Node]=node.get_children()
	children.reverse()
	for child: Node in children:_collect_native_buttons(child,found)
	# An original CheckBox (source_checkbox extends source_button) takes the
	# same native touch; it used to be left out, so no CheckBox reacted to a
	# finger (카드 컬렉션 CB_Check: activation never ran).
	var button: Variant=(node.get_meta("source_button") if node.has_meta("source_button") else (node.get_meta("source_checkbox") if node.has_meta("source_checkbox") else null))
	if is_instance_valid(button):found.append(button)

## The buttons of all windows but `except`, first those of the window drawn on
## top. A window whose own touch area fills the screen at `point` takes the
## whole touch, as such a widget does in the original client: no button of a
## window below it is offered (제작 결과: a touch beside 확인 chose recipes and
## favorites of the hidden 제작 window).
func _collect_window_buttons(point: Vector2, found: Array, except: Variant=null) -> void:
	var windows: Array[CanvasItem]=[]
	for scene: Node in _coordinates.get_children():
		if scene is CanvasItem and scene!=except and scene.visible:windows.append(scene)
	windows.sort_custom(func(a: CanvasItem, b: CanvasItem) -> bool:return _drawn_over(a,b.z_index,b.get_index()))
	var screen: Rect2=_original_screen()
	for window: CanvasItem in windows:
		_collect_native_buttons(window,found)
		if window.z_index>=CHROME_Z_LIMIT and window!=windows.back() and _takes_screen_at(window,point,screen):return

## The part of the original's 1600x675 screen that is seen. All windows are laid
## out in it; a 4:3 screen shows empty bars above and below it.
const ORIGINAL_SCREEN: Vector2=Vector2(1600,675)
func _original_screen() -> Rect2:
	var shown: Rect2=_coordinates.get_global_transform_with_canvas()*Rect2(Vector2((_design_size.x-ORIGINAL_SCREEN.x)*0.5,-ORIGINAL_SCREEN.y),ORIGINAL_SCREEN)
	return shown.intersection(_coordinates.get_viewport().get_visible_rect())

## Whether a visible touch area in `node` holds `point` and all of `screen`.
static func _takes_screen_at(node: Node, point: Vector2, screen: Rect2) -> bool:
	if node.is_queued_for_deletion() or node is Viewport or (node is CanvasItem and not node.visible):return false
	if node is Control and (node.mouse_filter==Control.MOUSE_FILTER_STOP or node.clip_contents):
		var area: Rect2=node.get_global_transform_with_canvas()*Rect2(Vector2.ZERO,node.size)
		if area.grow(1.0).encloses(screen):
			if node.mouse_filter==Control.MOUSE_FILTER_STOP and area.has_point(point):return true
		elif node.clip_contents:return false
	for child: Node in node.get_children():
		if _takes_screen_at(child,point,screen):return true
	return false

func _cancel_native_buttons() -> void:
	if _native_buttons!=null:_native_buttons.cancel()

## The router uses candidates only to acquire a new finger. An existing
## capture receives its release/drag directly, even after its node vanished.
func _native_button_candidates_needed(event: InputEvent) -> bool:
	return event is InputEventScreenTouch and event.pressed and not event.canceled and not _native_buttons.is_capturing()

func _route_workspace_source_actions(event: InputEvent, point: Vector2) -> bool:
	var buttons: Array=_workspace_source_buttons() if _native_button_candidates_needed(event) else []
	var routed: Dictionary=_native_buttons.route(event,point,buttons)
	if routed.get("handled",false):
		get_viewport().set_input_as_handled()
		return true
	return false

func _workspace_source_buttons() -> Array:
	var buttons: Array=[]
	if is_instance_valid(_full_menu_shell) and _full_menu_shell.is_visible_in_tree():
		_collect_native_buttons(_full_menu_shell,buttons)
	if _workspace_controls!=null:
		var shown: Dictionary=_workspace_controls.presentation()
		if is_instance_valid(shown.get("scene")):_collect_native_buttons(shown.scene,buttons)
	if _enhance_action!=null:
		var shown: Dictionary=_enhance_action.presentation()
		var button: Variant=shown.get("source_button")
		if is_instance_valid(button):buttons.append(button)
	if _quest_controls!=null:
		var shown: Dictionary=_quest_controls.presentation()
		if is_instance_valid(shown.get("scene")):_collect_native_buttons(shown.scene,buttons)
	if _inventory_lock_view!=null:
		var shown: Dictionary=_inventory_lock_view.presentation()
		if is_instance_valid(shown.get("scene")):_collect_native_buttons(shown.scene,buttons)
	return buttons

func _source_input_captured(hud: Node) -> bool:
	var pointer: Variant=hud.get("pointer_transfer")
	return (_native_buttons!=null and _native_buttons.is_capturing()) or (is_instance_valid(pointer) and pointer.get("pointer")!=-2)

func _process(_delta: float) -> void:
	var hitch_started: int = FRAME_HITCH.now()
	var hitch_nested: int = FRAME_HITCH.nested()
	_process_step(_delta)
	FRAME_HITCH.add_self("hud_main", hitch_started, hitch_nested)

func _process_step(_delta: float) -> void:
	if not is_instance_valid(_coordinates):return
	var hud: Node=_hud.get_ref() if _hud!=null else null
	if hud==null:return
	_warm_window_scripts(hud,_delta)
	# Stage times for the phone record (523.699: hud_main 101 ms/s, no split).
	var stage: int=FRAME_HITCH.now()
	if _joystick_view!=null:_joystick_view.refresh()
	stage=FRAME_HITCH.detail_next("hud.joystick",stage)
	if _pack.manifest.get("scenes",{}).has(Blessing.MEMBER):_refresh_blessing(hud)
	stage=FRAME_HITCH.detail_next("hud.blessing",stage)
	if _dungeon_controls!=null:_dungeon_controls.refresh(_coordinates)
	stage=FRAME_HITCH.detail_next("hud.dungeon",stage)
	if _workspace_controls!=null:_workspace_controls.refresh(_coordinates)
	stage=FRAME_HITCH.detail_next("hud.workspace",stage)
	if is_instance_valid(_char_scene):Vitals.refresh_poison(_char_scene,hud)
	if _icons_refresh_pending:refresh_quickslots()
	stage=FRAME_HITCH.detail_next("hud.vitals_quickslots",stage)
	if _pack.manifest.get("scenes",{}).has(AutoMessage.MEMBER):_refresh_auto_message()
	if _system_message_priority!=0:refresh_system_message()
	stage=FRAME_HITCH.detail_next("hud.messages",stage)
	if _inventory_view!=null:_inventory_view.expire_cache()
	_idle_release.step(self)
	if inventory_is_open():
		if not _source_input_captured(hud):
			var signature: int=_inventory_model_signature()
			if signature!=_inventory_signature:
				# Header only -> chrome; counts/markers/selection over the same rows
				# -> rows-only patch (it rebuilds itself when the rows changed).
				_inventory_result=_inventory_view.refresh_chrome() if _inventory_model_signature(true,false)==_inventory_rows_signature else _inventory_view.refresh_rows(true)
				if _inventory_result.get("handled",false) and not _inventory_result.get("refresh_pending",false):
					_inventory_signature=_inventory_model_signature()
					_inventory_structure_signature=_inventory_model_signature(false)
					_inventory_rows_signature=_inventory_model_signature(true,false)
	# A single bag tap keeps TWILIGHT's own floating item name (the bag's
	# item_name_hint over the tapped slot, see inventory_name_hint_context);
	# the original ToolTip header is not mounted for it.
	stage=FRAME_HITCH.detail_next("hud.inventory",stage)
	if _inventory_name_view!=null and _inventory_name_view.is_open():_inventory_name_view.close()
	if _inventory_lock_view!=null and not _source_input_captured(hud):
		_inventory_lock_result=_inventory_lock_view.refresh(_coordinates)
		var shown: Dictionary=_inventory_lock_view.presentation()
		var workspace: Variant=hud.get("workspace")
		var bag: Variant=hud.get("lineage_inventory_ui")
		if is_instance_valid(shown.get("scene")) and workspace is CanvasItem and bag is CanvasItem:
			shown.scene.z_as_relative=false
			shown.scene.z_index=workspace.z_index+bag.z_index+1
	if _enhance_action!=null:
		_enhance_action_result=_enhance_action.refresh()
		if not _enhance_action_result.get("ok",false):_enhance_action=null
	stage=FRAME_HITCH.detail_next("hud.lock_enhance",stage)
	if _combat_owns_pickup and _combat!=null and is_instance_valid(_combat_scene):_combat.refresh_pickup(_combat_scene)
	stage=FRAME_HITCH.detail_next("hud.pickup",stage)
	if not _pack.manifest.get("scenes",{}).has(Target.MEMBER):return
	var model: Dictionary=Target.selected_name(hud.get_parent())
	FRAME_HITCH.detail("hud.target",stage)
	if not model.get("ok",false):
		_target_result=model
		return
	if model==_target_model:return
	_target_model=model.duplicate(true)
	if is_instance_valid(_target_scene):
		_target_result=Target.refresh(_target_scene,model)
		return
	if _target_mount_attempted:return
	_target_mount_attempted=true
	_target_result=_mount_main_project(15688,Target.build(_pack,model))
	if _target_result.get("ok",false):
		_target_scene=_target_result.scene
		_target_result.erase("scene")

## Window scripts are read on a worker while the player is in play, so a first
## open does not compile them inside the tap. A held world (loading, class
## choice) does not count as play.
var _window_script_warm:=WINDOW_SCRIPT_WARM.new()

func _warm_window_scripts(hud: Node, delta: float) -> void:
	if _window_script_warm.done() or hud.get("class_picker_initial")==true:return
	var world: Node=hud.get_parent()
	if world!=null and world.is_processing():_window_script_warm.tick(delta)

## The original HUD buff strip (source_main_buff_strip), mounted on the first
## request; null when the pack lacks its records.
var _buff_strip: RefCounted
var _buff_strip_tried: bool=false
func buff_strip() -> RefCounted:
	if not _buff_strip_tried and _pack!=null and is_instance_valid(_coordinates):
		_buff_strip_tried=true
		var strip:=BuffStrip.new()
		if strip.mount(_pack,_coordinates,Callable(self,"_open_buff_info")):_buff_strip=strip
	return _buff_strip if _buff_strip!=null and is_instance_valid(_buff_strip.row) else null

func _open_buff_info() -> Dictionary:
	var hud: Node=_hud.get_ref() if _hud!=null else null
	if hud==null or not hud.has_method("open_buff_info"):return _fail("source_buff_info_unavailable")
	hud.call("open_buff_info")
	return {"ok":true}

func source_map_label_availability() -> bool:
	return _legacy_map_name_visible

func _inventory_original_image(entry: Dictionary, native_context: Dictionary) -> Dictionary:
	var hud: Node=_hud.get_ref() if _hud!=null else null
	return InventoryImages.resolve_owned(hud,entry,_native_icon_context(native_context))

func _equipment_original_image(record: Dictionary, native_context: Dictionary) -> Dictionary:
	var hud: Node=_hud.get_ref() if _hud!=null else null
	var name: String=str(record.get("name",""))
	return InventoryImages.resolve_owned(hud,{"name":name,"reference":name,"record":record},_native_icon_context(native_context))

func try_open_character_equipment() -> Dictionary:
	if _character_view==null or not is_instance_valid(_coordinates):return _fail("source_character_original_view_not_available")
	_cancel_native_buttons()
	_character_result=_character_view.open_equipment(_coordinates)
	return _character_result.duplicate(true)

func _quickslot_original_image(row: Dictionary, native_context: Dictionary) -> Dictionary:
	var hud: Node=_hud.get_ref() if _hud!=null else null
	return QuickslotImages.resolve(hud,row,_native_icon_context(native_context))

func _native_icon_context(context: Dictionary) -> Dictionary:
	var result: Dictionary=context.duplicate(true)
	result["source_slot_contract"]=_icon_slot_contract(str(context.get("member","")),int(context.get("node_offset",-1)))
	return result

## [pack instance, manifest SHA, member, node] -> the authored icon node's own
## contract. Reading it decodes that member's whole scene record from the pack:
## once for every slot of every bag line built, before.
var _icon_slot_contracts: Dictionary={}

func _icon_slot_contract(member: String, node_offset: int) -> Dictionary:
	var sha: Variant=_pack.get("manifest_sha256") if _pack!=null else null
	# Only a pinned pack (its manifest SHA in the key) is kept.
	if not sha is String or (sha as String).length()!=64:return Scene.external_scene_slot_contract(_pack,member,node_offset)
	var key: Array=[_pack.get_instance_id(),sha,member,node_offset]
	var kept: Variant=_icon_slot_contracts.get(key)
	if kept is Dictionary:return (kept as Dictionary).duplicate(true)
	var contract: Dictionary=Scene.external_scene_slot_contract(_pack,member,node_offset)
	if contract.get("ok",false):_icon_slot_contracts[key]=contract.duplicate(true)
	return contract

func refresh_source_icons() -> Dictionary:
	_icons_refresh_pending=true
	return refresh_quickslots()

func try_open_character_stats() -> Dictionary:
	if _character_view==null or not is_instance_valid(_coordinates):return _fail("source_character_original_view_not_available")
	_cancel_native_buttons()
	_character_result=_character_view.open_stats(_coordinates)
	return _character_result.duplicate(true)

func character_is_open() -> bool:
	return _character_view!=null and _character_view.is_open()

func character_blocks_point(point: Vector2) -> bool:
	return character_is_open() and _character_view.blocks_point(point)

func close_character() -> void:
	_cancel_native_buttons()
	if _character_view!=null:_character_view.close()
	_character_result.clear()
	_release_menu_page_leases()

func refresh_character_stats() -> Dictionary:
	if not character_is_open():return {"ok":true,"handled":false}
	_character_result=_character_view.refresh()
	if not _character_result.get("ok",false):
		var hud: Object=_hud.get_ref() if _hud!=null else null
		if hud!=null:hud.call("open_character")
	return _character_result.duplicate(true)

func try_open_npc_dialogue(owner: Control, resolved: Dictionary) -> Dictionary:
	if _npc_dialogue_view==null or not is_instance_valid(_coordinates):return _fail("source_npc_dialogue_original_view_not_available")
	_cancel_native_buttons()
	_npc_dialogue_result=_npc_dialogue_view.open(_coordinates,owner,resolved)
	return _npc_dialogue_result.duplicate(true)

func npc_dialogue_is_open() -> bool:
	return _npc_dialogue_view!=null and _npc_dialogue_view.is_open()

func bind_npc_dialogue_portrait(context_provider: Callable, image_provider: Callable) -> Dictionary:
	if _npc_dialogue_view==null:return _fail("source_npc_portrait_dialogue_scope_unavailable")
	return _npc_dialogue_view.bind_portrait(context_provider,image_provider)

func bind_enhance_action(forge: Control) -> Dictionary:
	close_enhance_action()
	if _pack==null:return _fail("source_enhance_action_original_pack_unavailable")
	if not _pack.manifest.get("scenes",{}).has(EnhanceAction.MEMBER):return {"ok":true,"handled":false,"code":"source_enhance_action_pack_scope_unavailable"}
	if not is_instance_valid(forge) or not is_instance_valid(_coordinates):return _fail("source_enhance_action_existing_owner_and_mount_required")
	_enhance_owner=weakref(forge)
	var listing: Variant=forge.get("listing")
	if listing is ItemList and is_instance_valid(listing):
		_enhance_listing=weakref(listing)
		listing.item_selected.connect(_enhance_selection_changed)
	return _mount_enhance_action(forge)

func bind_quest_controls(owner: Control) -> Dictionary:
	close_quest_controls()
	if _pack==null or not _pack.manifest.get("scenes",{}).has(QuestControls.MEMBER):return {"ok":true,"handled":false,"code":"source_quest_controls_pack_scope_unavailable"}
	var hud: Object=_hud.get_ref() if _hud!=null else null
	if hud==null or not is_instance_valid(_coordinates):return _fail("source_quest_controls_actual_host_required")
	var candidate=QuestControls.new()
	_quest_controls_result=candidate.configure(_pack,hud,owner,_coordinates)
	if _quest_controls_result.get("ok",false):
		_quest_controls=candidate
		_quest_owner=weakref(owner)
		if owner.has_signal("source_category_changed"):owner.connect("source_category_changed",_quest_category_changed)
		var shown: Dictionary=candidate.presentation()
		var workspace: Variant=hud.get("workspace")
		if is_instance_valid(shown.get("scene")) and workspace is CanvasItem:
			shown.scene.z_as_relative=false
			shown.scene.z_index=workspace.z_index+1
	return _quest_controls_result.duplicate(true)

func _quest_category_changed(_category: String) -> void:
	if _quest_controls!=null:_quest_controls_result=_quest_controls.refresh()

## Three workspace views configure against their own verified assets on the
## first request. Remember a rejection until the HUD binds a different pack.
func _configure_workspace_window(path: String) -> RefCounted:
	if _pack == null or not is_instance_valid(_coordinates) or _unavailable_workspace_windows.has(path):
		return null
	var hud: Node = _hud.get_ref() if _hud != null else null
	if not is_instance_valid(hud): return null
	# Only window scripts (res://scripts/) are loaded here, never a picture.
	if not path.begins_with("res://scripts/"): return null
	var script := load(path) as Script
	if script != null:
		var window: RefCounted = script.new()
		if window.configure(_pack, hud).get("ok", false):
			window.closed.connect(_workspace_window_closed)
			return window
	_unavailable_workspace_windows[path] = true
	return null

func _workspace_window_closed() -> void:
	var hud: Node = _hud.get_ref() if _hud != null else null
	if is_instance_valid(hud) and hud.has_method("_close_workspace"): hud.call("_close_workspace")

func try_open_quest_window(world: Node, claim: Callable) -> Dictionary:
	if _quest_window==null:_quest_window=_configure_workspace_window(QUEST_WINDOW_SCRIPT)
	if _quest_window==null or not is_instance_valid(_coordinates):return _fail("source_quest_window_pack_scope_unavailable")
	_cancel_native_buttons()
	return _quest_window.open(_coordinates,world,claim)

func can_open_shop_window() -> bool:
	if _shop_window==null:_shop_window=_configure_workspace_window(SHOP_WINDOW_SCRIPT)
	return _shop_window!=null and is_instance_valid(_coordinates)

## Builds the shop's list for the window that opens next (its own first
## reading); without the window the list is built alone.
func prepare_shop_window(build: Callable) -> void:
	if can_open_shop_window():_shop_window.prepare(build)
	else:build.call()

func try_open_shop_window(panel: Control) -> Dictionary:
	if not can_open_shop_window():return _fail("source_shop_window_pack_scope_unavailable")
	_cancel_native_buttons()
	var result: Dictionary=_shop_window.open(_coordinates,panel)
	return result

func shop_window_is_open() -> bool:
	return _shop_window!=null and _shop_window.is_open()

func close_shop_window() -> void:
	_cancel_native_buttons()
	if _shop_window!=null:_shop_window.close()
	_release_menu_page_leases()

func try_open_change_window(category: String, apply_scroll: Callable = Callable(), slot: int = 0) -> Dictionary:
	if _change_window==null:_change_window=_configure_workspace_window(CHANGE_WINDOW_SCRIPT)
	if _change_window==null or not is_instance_valid(_coordinates):return _fail("source_change_window_pack_scope_unavailable")
	_cancel_native_buttons()
	var result: Dictionary=_change_window.open(_coordinates,category,apply_scroll,slot)
	return result

func change_window_is_open() -> bool:
	return _change_window!=null and _change_window.is_open()

func close_change_window() -> void:
	_cancel_native_buttons()
	if _change_window!=null:_change_window.close()
	_release_menu_page_leases()

func quest_window_is_open() -> bool:
	return _quest_window!=null and _quest_window.is_open()

func refresh_quest_window() -> Dictionary:
	return _quest_window.refresh() if quest_window_is_open() else {"ok":true,"handled":false}

func close_quest_window() -> void:
	_cancel_native_buttons()
	if _quest_window!=null:_quest_window.close()
	_release_menu_page_leases()

func close_quest_controls() -> void:
	_cancel_native_buttons()
	var owner: Object=_quest_owner.get_ref() if _quest_owner!=null else null
	if is_instance_valid(owner) and owner.has_signal("source_category_changed") and owner.is_connected("source_category_changed",_quest_category_changed):owner.disconnect("source_category_changed",_quest_category_changed)
	_quest_owner=null
	if _quest_controls!=null:_quest_controls.close()
	_quest_controls=null
	_quest_controls_result.clear()
	_release_menu_page_leases()

func _mount_enhance_action(forge: Control) -> Dictionary:
	if _enhance_action!=null:_enhance_action.close()
	_enhance_action=null
	var candidate=EnhanceAction.new()
	_enhance_action_result=candidate.configure(_pack,forge,_coordinates)
	if _enhance_action_result.get("ok",false):
		_enhance_action=candidate
		set_process(true)
		var shown: Dictionary=candidate.presentation()
		var hud: Object=_hud.get_ref() if _hud!=null else null
		var workspace: Variant=hud.get("workspace") if hud!=null else null
		if is_instance_valid(shown.get("scene")) and workspace is CanvasItem:
			# Host the authored source button above this existing workspace,
			# while its existing companion/detail/modal windows retain priority.
			shown.scene.z_as_relative=false
			shown.scene.z_index=workspace.z_index+1
	return _enhance_action_result.duplicate(true)

func _enhance_selection_changed(_index: int) -> void:
	var forge: Object=_enhance_owner.get_ref() if _enhance_owner!=null else null
	if forge is Control:_mount_enhance_action(forge)

func close_enhance_action() -> void:
	_cancel_native_buttons()
	if _enhance_action!=null:_enhance_action.close()
	_enhance_action=null
	var listing: Object=_enhance_listing.get_ref() if _enhance_listing!=null else null
	if is_instance_valid(listing) and listing.item_selected.is_connected(_enhance_selection_changed):listing.item_selected.disconnect(_enhance_selection_changed)
	_enhance_listing=null
	_enhance_owner=null

func close_npc_dialogue() -> void:
	_cancel_native_buttons()
	if _npc_dialogue_view!=null:_npc_dialogue_view.close()
	_release_menu_page_leases()

func source_message_label_availability() -> bool:
	return _legacy_message_visible

func set_system_message_priority(priority: int, routing_basis: Dictionary) -> Dictionary:
	if priority not in [1,2]:return _fail("source_system_message_explicit_priority_1_or_2_required")
	if routing_basis.is_empty():return _fail("source_system_message_explicit_routing_basis_required")
	if _system_message_priority!=priority:_system_message_model.clear()
	_system_message_priority=priority
	_system_message_routing=routing_basis.duplicate(true)
	return refresh_system_message()

func refresh_system_message() -> Dictionary:
	if _refine_outcome_scene()!=null:
		if is_instance_valid(_system_message_scene):_system_message_scene.hide()
		_back_system_message("")
		var previous_label: Object=_legacy_message.get_ref() if _legacy_message!=null else null
		if previous_label!=null:previous_label.hide()
		return {"ok":true,"handled":true,"covered_by_refine_outcome":true}
	if _system_message_priority==0:return {"ok":true,"handled":false}
	var hud: Object=_hud.get_ref() if _hud!=null else null
	if hud==null or not is_instance_valid(_coordinates):return _fail("source_system_message_existing_host_unavailable")
	var current: Dictionary=SystemMessage.snapshot(hud)
	if not current.get("ok",false):return _system_message_failed(current)
	var model: Dictionary={"priority":_system_message_priority,"text":current.text}
	if model==_system_message_model:
		if is_instance_valid(_system_message_scene) and _system_message_result.get("ok",false):
			_place_system_message()
			_system_message_scene.show()
			_back_system_message(current.text)
		_system_message_result["priority_routing"]=_system_message_routing.duplicate(true)
		return _system_message_result.duplicate(true)
	_system_message_model=model
	var result: Dictionary
	if is_instance_valid(_system_message_scene) and _system_message_rendered_priority==_system_message_priority:
		result=SystemMessage.refresh(_system_message_scene,hud)
	else:
		var contract: Dictionary=SystemMessage.build(_pack,hud,_system_message_priority)
		if not contract.get("ok",false):return _system_message_failed(contract)
		var scope: Array[int]=[]
		scope.assign(contract.source_node_offsets)
		var next:=Scene.new()
		result=next.configure_project(_pack,contract.parent_member,contract.parent_project_offset,contract.bindings,scope)
		if not result.get("ok",false):next.free();return _system_message_failed(result)
		var previous: Node2D=_system_message_scene
		_coordinates.add_child(next)
		_system_message_scene=next
		_system_message_home=next.position
		_system_message_rendered_priority=_system_message_priority
		if is_instance_valid(previous) and not previous.is_queued_for_deletion():
			previous.hide()
			previous.queue_free()
	if not result.get("ok",false):return _system_message_failed(result)
	# The client's system message is drawn over its open windows (Shop_All,
	# Store_All, Map_All ... at z 150-170 here); under them a refusal such as
	# 다이아 부족 was invisible (TWILIGHT 근사: one layer above every window).
	_system_message_scene.z_index=SYSTEM_MESSAGE_Z
	_place_system_message()
	_system_message_scene.show()
	_back_system_message(current.text)
	var label: Object=_legacy_message.get_ref() if _legacy_message!=null else null
	if label!=null:label.visible=false
	_system_message_result={"ok":true,"handled":true,"priority":_system_message_priority,"priority_routing":_system_message_routing.duplicate(true),"text":current.text,"existing_timer_retained":true,"off_animation_played":false,"partial_source_scene":true,"complete_screen_contract":false,"game_state_written":false}
	return _system_message_result.duplicate(true)

## The authored bottom line (600,140) crosses EnchantScene's 강화 시작 button
## (600,150). TWILIGHT 근사: over that window it is drawn below the window's
## last text line (the 안전 인챈트 경고 at y 103) instead.
func _place_system_message() -> void:
	var drop: float=ENCHANT_MESSAGE_DROP if _system_message_rendered_priority==2 and enchant_window_is_open() else 0.0
	_system_message_scene.position=_system_message_home+Vector2(0.0,drop)

## The message text has no ground of its own and lay unreadable over a window's
## texts. Over an open window it stands on the band of the client's general
## notice (Common_SystemMessage Img_BG, 600 x 30).
var _message_band: Node2D
var _message_band_text: String=""

func _back_system_message(text: String) -> void:
	if text.is_empty() or not any_window_open():
		if is_instance_valid(_message_band):
			_message_band.hide()
			_message_band.queue_free()
		_message_band=null
		return
	if not is_instance_valid(_message_band):
		if not _pack.manifest.get("scenes",{}).has(LOOT_NOTICE):return
		var scene:=Scene.new()
		if not scene.configure_nodes(_pack,LOOT_NOTICE,[124,668],{668:{"role":"consume","touch_enabled":false}}).get("ok",false):
			scene.free()
			return
		_coordinates.add_child(scene)
		scene.z_index=SYSTEM_MESSAGE_Z
		# Authored at alpha 76 for the open field. TWILIGHT 근사: nearly solid
		# here, or the window's text under it is still read into the message.
		scene.modulate.a=3.0
		_message_band=scene
		_message_band_text=""
	_message_band.show()
	if text==_message_band_text and _message_band.get_meta("at",Vector2.INF)==_system_message_scene.position:return
	var node: Node2D=_system_message_scene.source_nodes.get(SystemMessage.TEXT_OFFSET)
	var label: Variant=node.get_meta("source_text") if is_instance_valid(node) and node.has_meta("source_text") else null
	if not is_instance_valid(label):
		_message_band.hide()
		return
	_message_band_text=text
	_message_band.set_meta("at",_system_message_scene.position)
	var block: Rect2=label.source_block()
	var to_window: Transform2D=(_coordinates as Node2D).global_transform.affine_inverse()*(label as Node2D).global_transform
	var centre: Vector2=to_window*block.get_center()
	# Wider and taller only for a long or several-line message.
	_message_band.scale=Vector2(maxf(1.0,(block.size.x+80.0)/600.0),maxf(1.0,(block.size.y+8.0)/30.0))
	_message_band.position=centre-(_message_band.source_nodes[124] as Node2D).position*_message_band.scale
	# Under the text: both stand at SYSTEM_MESSAGE_Z. A band already before the
	# text stays; moving it to the text's place would put it over the text.
	var at: int=_system_message_scene.get_index()
	if _message_band.get_index()>at:_coordinates.move_child(_message_band,at)

func show_collection_notice(title: String, effects: String = "", finished: Callable = Callable()) -> bool:
	var result: Dictionary = preload("res://scripts/ui/original_ui/source_main_collection_notice.gd").mount(_pack,_coordinates,title,effects)
	if not result.get("ok",false): return false
	clear_collection_notice()
	_collection_notice = result.scene
	if finished.is_valid():_collection_notice.tree_exited.connect(finished,CONNECT_ONE_SHOT)
	return true

func clear_collection_notice() -> void:
	if not is_instance_valid(_collection_notice): return
	_collection_notice.hide()
	_collection_notice.queue_free()
	_collection_notice = null

func _system_message_failed(reason: Dictionary) -> Dictionary:
	if is_instance_valid(_system_message_scene):_system_message_scene.hide()
	_back_system_message("")
	var label: Object=_legacy_message.get_ref() if _legacy_message!=null else null
	if label!=null:label.visible=_legacy_message_visible
	_system_message_result=reason.duplicate(true)
	_system_message_result["handled"]=false
	_system_message_result["priority_routing"]=_system_message_routing.duplicate(true)
	return _system_message_result.duplicate(true)

func refresh_quickslots(counted_slots: Array[int] = []) -> Dictionary:
	var hud: Node=_hud.get_ref() if _hud!=null else null
	if hud==null or not is_instance_valid(_coordinates):return _fail("source_quickslot_host_unavailable")
	if _source_input_captured(hud):
		# A page or AUTO edit can publish while the pointer owns these controls.
		# Refresh once after cleanup and outside input dispatch.
		var transfer: Variant=hud.get("pointer_transfer")
		if _quickslot_view!=null and is_instance_valid(transfer) and transfer.get("pointer")!=-2 and transfer.has_signal("capture_finished"):
			if not transfer.is_connected("capture_finished",refresh_quickslots):
				transfer.connect("capture_finished",refresh_quickslots,CONNECT_ONE_SHOT|CONNECT_DEFERRED)
		return {"ok":true,"handled":_quickslot_view!=null and _quickslot_view.is_open(),"refresh_pending":true}
	if _icons_refresh_pending:
		_icons_refresh_pending=false
		if character_is_open():_character_view.refresh_equipment_icons()
		if _inventory_view!=null:_inventory_view.invalidate_parked_cache()
		if inventory_is_open():
			_inventory_result=_inventory_view.refresh()
			if _inventory_result.get("handled",false) and not _inventory_result.get("refresh_pending",false):
				_inventory_signature=_inventory_model_signature()
				_inventory_structure_signature=_inventory_model_signature(false)
				_inventory_rows_signature=_inventory_model_signature(true,false)
		# Re-registration can replace an icon descriptor without changing its
		# entry/page. It waits for the existing active gesture to finish.
		if _quickslot_view!=null:_quickslot_view.close()
	if _quickslot_view==null:return {"ok":true,"handled":false,"code":"source_quickslot_pack_scope_unavailable"}
	if not counted_slots.is_empty() and _quickslot_view.refresh_counted_slots(counted_slots):
		return {"ok":true,"handled":true,"partial_source_scene":true,"complete_screen_contract":false}
	_quickslot_result=_quickslot_view.refresh() if _quickslot_view.is_open() else _quickslot_view.open(_coordinates)
	sync_legacy_visibility()
	return _quickslot_result.duplicate(true)

func quickslot_hit_at(viewport_point: Vector2) -> Dictionary:
	return _quickslot_view.hit_at(viewport_point) if _quickslot_view!=null else {}

func quickslot_control(visible_index: int) -> Control:
	return _quickslot_view.control_for(visible_index) if _quickslot_view!=null else null

func quickslots_block_point(viewport_point: Vector2) -> bool:
	return _quickslot_view!=null and _quickslot_view.blocks_point(viewport_point)

func quickslot_band_rect() -> Rect2:
	return _quickslot_view.band_rect() if _quickslot_view!=null else Rect2()

func source_quickslot_availability() -> Array:
	var values: Array=[]
	for record: Dictionary in _legacy_quickslots:values.append(record.visible)
	return values

func source_blessing_control_availability() -> Array:
	var values: Array=[]
	for record: Dictionary in _legacy_blessing:values.append(record.visible)
	return values

## The original 아인하사드의 축복 balloon (with its rates) is on the HUD.
func source_blessing_balloon_ready() -> bool:
	return is_instance_valid(_blessing_scene) and _blessing_info_in_scope

func source_blessing_status() -> Dictionary:
	return _blessing_result.duplicate(true)

func dungeon_blocks_point(point: Vector2) -> bool:
	return _dungeon_controls!=null and _dungeon_controls.blocks_point(point)

func workspace_controls_block_point(point: Vector2) -> bool:
	return _workspace_controls!=null and _workspace_controls.blocks_point(point)

func crafting_search_is_open() -> bool:
	return (_production_window!=null and _production_window.search_is_open()) or (_workspace_controls!=null and _workspace_controls.search_is_open())

func close_crafting_search() -> void:
	_cancel_native_buttons()
	if _production_window!=null:_production_window.close_search()
	if _workspace_controls!=null:_workspace_controls.close_search()

## Why the original inventory view was not configured ({} once it was).
var _inventory_configure_problem: Dictionary={"ok":false,"code":"source_inventory_original_pack_scope_unavailable"}

func try_open_inventory() -> Dictionary:
	if _inventory_view==null:
		var problem: Dictionary=_inventory_configure_problem.duplicate() if not _inventory_configure_problem.is_empty() else {"code":"source_inventory_original_pack_scope_unavailable"}
		problem.merge({"ok":false,"handled":false},true)
		return problem
	if not is_instance_valid(_coordinates):return {"ok":false,"handled":false,"code":"source_main_not_configured"}
	_inventory_result=_inventory_view.open(_coordinates)
	if _inventory_result.get("handled",false):
		var presented: Dictionary=_inventory_view.presentation()
		var native_scene: Node2D=presented.get("scene")
		if is_instance_valid(native_scene):
			native_scene.z_index=150
			native_scene.visible=true
		_inventory_signature=_inventory_model_signature()
		_inventory_structure_signature=_inventory_model_signature(false)
		_inventory_rows_signature=_inventory_model_signature(true,false)
	return _inventory_result.duplicate(true)

func inventory_is_open() -> bool:
	return _inventory_view!=null and _inventory_view.is_open()

func inventory_search_is_open() -> bool:
	return inventory_is_open() and _inventory_view.search_is_open()

func close_inventory_search() -> void:
	_cancel_native_buttons()
	if _inventory_view!=null:_inventory_view.close_search()

func close_inventory() -> void:
	var owned_open: bool=inventory_is_open()
	_cancel_native_buttons()
	if _inventory_name_view!=null:_inventory_name_view.close()
	close_item_tooltip()
	if _inventory_view!=null:_inventory_view.close()
	_clear_inventory_presentation()
	var hud: Object=_hud.get_ref() if _hud!=null else null
	var bag: Variant=hud.get("lineage_inventory_ui") if hud!=null else null
	if owned_open and is_instance_valid(bag):
		if bag.has_method("cancel_solvent_target"):bag.call("cancel_solvent_target")
		if bag.has_method("_hide_item_name"):bag.call("_hide_item_name")

func _inventory_view_closed() -> void:
	_clear_inventory_presentation()
	inventory_closed.emit()

func _inventory_view_fallback(reason: Dictionary) -> void:
	# Unsupported selection/filter states retire the native view without its
	# closed signal. Release the old successful snapshot on this path too.
	_clear_inventory_presentation()
	inventory_return_to_current_requested.emit(reason)

func _clear_inventory_presentation() -> void:
	# These are diagnostic snapshots, not inventory or save ownership. Their
	# nested owner results can keep every closed slot texture alive.
	_inventory_result.clear()
	_inventory_name_result.clear()
	_release_menu_page_leases()

func _release_menu_page_leases() -> void:
	# Active sprites/fonts own their textures. Decoded atlas pages are only
	# needed to construct new textures and can return to the bounded idle pool.
	# Another active view remains valid and a later decode re-acquires a page.
	if _pack!=null and _pack.has_method("release_cache_leases"):
		_pack.release_cache_leases()

func inventory_name_hint_context(reference: String) -> Dictionary:
	if not inventory_is_open():return {}
	var context: Dictionary=_inventory_view.name_hint_context(reference)
	var canvas: Control=_canvas.get_ref() if _canvas!=null else null
	if context.get("ok",false) and is_instance_valid(canvas):context["host"]=canvas
	return context

## The bag's information popup (ToolTipScene Inventory_ToolTip_Layout at
## 1008,345) lies over the bag (FloatingUiScene Inventory_All_Layout at
## 1015,345), its panel covering every slot. A touch on one of the popup's
## own buttons stays the popup's; any other touch over a bag slot belongs to
## that slot (user request #21, coordinator decision 2026-12-10: one tap
## selects another slot). The tap then closes the popup
## (close_item_tooltip_for_slot_tap).
func inventory_hit_at(viewport_point: Vector2) -> Dictionary:
	if item_tooltip_is_open() and _item_tooltip.blocks_point(viewport_point) and _item_tooltip.button_at(viewport_point):return {}
	return _inventory_view.hit_at(viewport_point) if inventory_is_open() and not inventory_search_is_open() else {}

## A bag slot tap made while the popup lies over the bag closes the popup in
## the same tap. True when a popup was open.
func close_item_tooltip_for_slot_tap() -> bool:
	if not item_tooltip_is_open():return false
	close_item_tooltip()
	return true

## Shows or hides the open bag's scene without closing it (a TWILIGHT
## workspace window lies over it).
func set_inventory_shown(shown: bool) -> void:
	if not inventory_is_open():return
	var scene: Variant=_inventory_view.presentation().get("scene")
	if scene is CanvasItem and is_instance_valid(scene) and (scene as CanvasItem).visible!=shown:
		if not shown:_cancel_native_buttons()
		(scene as CanvasItem).visible=shown

## True when an original window opened after the bag (a later sibling drawn
## over it) covers `viewport_point`: the bag stays open below other windows,
## and the window on top owns the touch there.
func inventory_covered_at(viewport_point: Vector2) -> bool:
	if not inventory_is_open() or not is_instance_valid(_coordinates):return false
	var bag: Variant=_inventory_view.presentation().get("scene")
	if not bag is CanvasItem or not is_instance_valid(bag) or (bag as Node).get_parent()!=_coordinates:return false
	var bag_z: int=(bag as CanvasItem).z_index
	var after: bool=false
	# The bag's own item popup (ToolTipScene) is not a window over the bag: a
	# touch off its buttons still reaches the bag slot below it, and its own
	# blocks_point decides where it takes the touch (inventory_blocks_point).
	var tip: Variant=_item_tooltip.get("_scene") if _item_tooltip!=null and _item_tooltip.is_open() else null
	for scene: Node in _coordinates.get_children():
		if scene==bag:
			after=true
			continue
		if not scene is CanvasItem or scene==tip:continue
		var z: int=(scene as CanvasItem).z_index
		if z>=CHROME_Z_LIMIT and (z>bag_z or (z==bag_z and after)) and (_window_covers_point(scene,viewport_point) or _window_fills_screen_at(scene,viewport_point)):return true
	return false

func _passing_notice(scene: Node) -> bool:
	return is_same(scene,_system_message_scene) or is_same(scene,_message_band) or is_same(scene,_loot_notice) or is_same(scene,_collection_notice) or (_siege_hud!=null and is_same(scene,_siege_hud.notice()))

## True while no other original window lies above the open bag.
func inventory_is_topmost() -> bool:
	if not inventory_is_open() or not is_instance_valid(_coordinates):return false
	var bag: Variant=_inventory_view.presentation().get("scene")
	if not bag is CanvasItem or not is_instance_valid(bag) or (bag as Node).get_parent()!=_coordinates:return true
	var bag_z: int=(bag as CanvasItem).z_index
	var after: bool=false
	for scene: Node in _coordinates.get_children():
		if scene==bag:
			after=true
			continue
		# Passing notices are drawn over every window and are not windows.
		if _passing_notice(scene):continue
		if not scene is CanvasItem or scene.is_queued_for_deletion() or not (scene as CanvasItem).is_visible_in_tree():continue
		var z: int=(scene as CanvasItem).z_index
		if z>=CHROME_Z_LIMIT and (z>bag_z or (z==bag_z and after)):return false
	return true

## Brings the open bag above the original windows opened after it (the HUD
## bag button while another window covers it); false when nothing covered it.
func raise_inventory() -> bool:
	if not inventory_is_open() or not is_instance_valid(_coordinates):return false
	var bag: Variant=_inventory_view.presentation().get("scene")
	if not bag is CanvasItem or not is_instance_valid(bag) or (bag as Node).get_parent()!=_coordinates:return false
	# Only a window lying over the bag's own frame counts (a window beside it,
	# such as the character window, leaves the button closing the bag).
	var bounds: Control=_inventory_view.gesture_bounds()
	if not is_instance_valid(bounds):return false
	var frame: Rect2=bounds.get_global_transform_with_canvas()*Rect2(Vector2.ZERO,bounds.size)
	var covered: bool=false
	for at: Vector2 in [frame.get_center(),frame.position+frame.size*Vector2(0.2,0.2),frame.position+frame.size*Vector2(0.8,0.2),frame.position+frame.size*Vector2(0.2,0.8),frame.position+frame.size*Vector2(0.8,0.8)]:
		if inventory_covered_at(at):covered=true
	if not covered:return false
	var top: int=(bag as CanvasItem).z_index
	for scene: Node in _coordinates.get_children():
		if scene!=bag and scene is CanvasItem and (scene as CanvasItem).is_visible_in_tree() and (scene as CanvasItem).z_index>=CHROME_Z_LIMIT:top=maxi(top,(scene as CanvasItem).z_index)
	_cancel_native_buttons()
	(bag as CanvasItem).z_index=top
	_coordinates.move_child(bag,-1)
	return true

func inventory_blocks_point(viewport_point: Vector2) -> bool:
	if item_tooltip_is_open() and _item_tooltip.blocks_point(viewport_point):return true
	# Where a later window covers the bag, that window owns the point.
	return inventory_is_open() and (_inventory_view.blocks_point(viewport_point) or _inventory_view.search_blocks_point(viewport_point)) and not inventory_covered_at(viewport_point)

func inventory_lock_blocks_point(viewport_point: Vector2) -> bool:
	if _inventory_lock_view==null:return false
	var shown: Dictionary=_inventory_lock_view.presentation()
	for control: Variant in shown.get("controls",[]):
		if control is Control and control.is_visible_in_tree() and Rect2(Vector2.ZERO,control.size).has_point(control.get_global_transform_with_canvas().affine_inverse()*viewport_point):return true
	return false

func inventory_scroll_by(screen_delta_y: float) -> Dictionary:
	return _inventory_view.scroll_by(screen_delta_y) if inventory_is_open() and not inventory_search_is_open() else _fail("source_inventory_not_open")

func inventory_gesture_bounds() -> Control:
	return _inventory_view.gesture_bounds() if inventory_is_open() else null

func inventory_select(reference: String) -> Dictionary:
	return _inventory_view.select(reference) if inventory_is_open() else _fail("source_inventory_not_open")

func inventory_move_pending() -> bool:
	return inventory_is_open() and _inventory_view.move_pending()

func cancel_inventory_move() -> void:
	if inventory_move_pending() or inventory_multi_pending():_inventory_view.cancel_move()

func inventory_multi_pending() -> bool:
	return inventory_is_open() and _inventory_view.multi_pending()

func inventory_refresh_actions() -> Dictionary:
	return _inventory_view.refresh_actions() if inventory_is_open() else _fail("source_inventory_not_open")

## An original font of the pack (Font/font_B.ttf for slot/tooltip text).
func original_font(path: String) -> FontFile:
	return _pack.font({"path":path,"plistFile":"","resourceType":0}) if _pack!=null and _pack.has_method("font") else null

func inventory_activate_selected(reference: String) -> Dictionary:
	return _inventory_view.activate_selected(reference) if inventory_is_open() else _fail("source_inventory_not_open")

func _inventory_selection_refreshed() -> void:
	# The native view already patched selection on every existing slot. Only
	# acknowledge that work if the last full view still represents all other
	# owner state; concurrent filter, equipment, amount/model or layout changes
	# must retain the normal full refresh on the next uncaptured frame.
	if inventory_is_open() and _inventory_model_signature(false)==_inventory_structure_signature:
		_inventory_signature=_inventory_model_signature()
		_inventory_rows_signature=_inventory_model_signature(true,false)

func _inventory_model_signature(include_selection: bool=true, include_header: bool=true) -> int:
	var hud: Node=_hud.get_ref() if _hud!=null else null
	var bag: Variant=hud.get("lineage_inventory_ui") if hud!=null else null
	if not is_instance_valid(bag):return 0
	var search: Variant=bag.get("search_line")
	var grid: Variant=bag.get("item_grid")
	var state: Variant=bag.get("character_state")
	# Only the slot count belongs to the native footer. Keep the broader
	# invalidation guard for owners without a slot label.
	var count: Variant=null
	if include_header:
		var label: Variant=bag.get("capacity_label")
		if label is Label:
			var text: String=label.text
			count=text.get_slice(" · ",text.get_slice_count(" · ")-1)
		elif state is Dictionary:
			count=[state.get("carried_points",state.get("current_weight")),state.get("max_weight"),state.get("carrying_capacity")]
	return hash([bag.get("inventory_grid_dirty"),bag.get("inventory_list_rebuilds"),bag.get("native_quantity_revision"),bag.get("category_filter"),bag.get("selected_item") if include_selection else null,bag.get("item_notice_revision") if include_selection else null,bag.get("detail_active"),search.text if search is LineEdit else "",grid.columns if grid is GridContainer else 0,state.get("gold") if include_header and state is Dictionary else null,count,InventoryView.worn_marks(state.get("equipped_items")) if state is Dictionary else null,state.get("equipped_ammo") if state is Dictionary else null,state.get("item_locks") if state is Dictionary else null,bag.call("extra_worn") if bag.has_method("extra_worn") else null])

## --- Original 523 domination stone window (source_main_domination_stone_window)
var _domination_window: RefCounted

func _domination() -> RefCounted:
	if _domination_window!=null:return _domination_window
	var hud: Node=_hud.get_ref() if _hud!=null else null
	if _pack==null or hud==null:return null
	var window=load("res://scripts/ui/original_ui/source_main_domination_stone_window.gd").new()
	if not window.configure(_pack,hud).get("ok",false):return null
	window.closed.connect(func() -> void:
		if hud.has_method("_close_workspace"):hud.call("_close_workspace"))
	_domination_window=window
	return window

func try_open_domination_window(world: Node) -> Dictionary:
	var window: RefCounted=_domination()
	if window==null or not is_instance_valid(_coordinates):return _fail("source_domination_window_pack_scope_unavailable")
	_cancel_native_buttons()
	return window.open(_coordinates,world)

func domination_window_is_open() -> bool:
	return _domination_window!=null and _domination_window.is_open()

func close_domination_window() -> void:
	if _domination_window!=null and _domination_window.is_open():
		_cancel_native_buttons()
		_domination_window.close()

## --- Original 523 콘텐츠 현황판 (source_main_status_board, world.routines)
var _status_board: RefCounted

func try_open_status_board(world: Node) -> Dictionary:
	var hud: Node=_hud.get_ref() if _hud!=null else null
	if _status_board==null and _pack!=null and hud!=null:
		var board=(load("res://scripts/ui/original_ui/source_main_status_board.gd") as Script).new()
		if board.configure(_pack,hud).get("ok",false):
			board.closed.connect(func() -> void:
				if hud.has_method("_close_workspace"):hud.call("_close_workspace"))
			_status_board=board
	if _status_board==null or not is_instance_valid(_coordinates):return _fail("source_status_board_pack_scope_unavailable")
	_cancel_native_buttons()
	return _status_board.open(_coordinates,world)

func can_open_board_mission() -> bool:
	if _quest_window==null:_quest_window=_configure_workspace_window(QUEST_WINDOW_SCRIPT)
	return _quest_window!=null and _quest_window.has_mission_tab()

func open_board_mission(type_id: int) -> Dictionary:
	var hud: Node=_hud.get_ref() if _hud!=null else null
	if hud==null or not status_board_is_open() or not can_open_board_mission() or not _quest_window.prepare_board_mission(type_id):
		return _fail("source_status_board_mission_unavailable")
	hud.open_quests()
	if not quest_window_is_open():
		hud.open_status_board()
		return _fail("source_status_board_mission_failed")
	return {"ok":true,"handled":true,"mission_type":type_id}

## 오림의 흔적's 업적 button (source_main_dungeon_window): whether the quest
## window can show its six original achievements, and whether one can be received.
func orim_achievements(world: Node) -> Dictionary:
	if _quest_window==null:_quest_window=_configure_workspace_window(QUEST_WINDOW_SCRIPT)
	return _quest_window.orim_offer(world) if _quest_window!=null else {"offered":false,"claimable":false}

func open_orim_achievements() -> Dictionary:
	var hud: Node=_hud.get_ref() if _hud!=null else null
	if hud==null or _quest_window==null or not dungeon_window_is_open():return _fail("source_orim_achievements_unavailable")
	var back: Callable=_back_to_orim.bind(_dungeon_window.place())
	if not _quest_window.prepare_orim(back):return _fail("source_orim_achievements_unavailable")
	hud.open_quests()
	if quest_window_is_open():return {"ok":true,"handled":true}
	_quest_window.forget_orim()
	back.call()
	return _fail("source_orim_achievements_unavailable")

func _back_to_orim(place: Dictionary) -> void:
	var hud: Node=_hud.get_ref() if _hud!=null else null
	if not is_instance_valid(hud):return
	_dungeon_window.resume=place
	hud._open_source_dungeons("orim",0,"source_dungeons","던전")

func status_board_is_open() -> bool:
	return _status_board!=null and _status_board.is_open()

func close_status_board() -> void:
	if status_board_is_open():
		_cancel_native_buttons()
		_status_board.close()

## Why a lazily made original window is unavailable: its configure result
## (e.g. a CSB member an older UI add-on lacks), else the pack scope.
var _window_problems: Dictionary={}

func _window_problem(window: String) -> Dictionary:
	var problem: Dictionary=_window_problems.get(window,{})
	if problem.is_empty() or problem.get("ok",false) or not is_instance_valid(_coordinates):return _fail("source_%s_pack_scope_unavailable" % window)
	var result: Dictionary={"ok":false,"handled":false,"code":str(problem.get("code","source_%s_pack_scope_unavailable" % window))}
	if problem.has("member"):result["member"]=str(problem.member)
	return result

## --- Original 523 skill window (source_main_skill_window)
var _skill_window: RefCounted

func try_open_skill_window() -> Dictionary:
	var hud: Node=_hud.get_ref() if _hud!=null else null
	if _skill_window==null and _pack!=null and hud!=null:
		var phase: int=FRAME_HITCH.now()
		var window=(load("res://scripts/ui/original_ui/source_main_skill_window.gd") as Script).new()
		var configured: Dictionary=window.configure(_pack,hud)
		FRAME_HITCH.detail("skills.window_script",phase)
		_window_problems["skill_window"]=configured
		if configured.get("ok",false):
			window.closed.connect(func() -> void:
				if hud.has_method("_close_workspace"):hud.call("_close_workspace"))
			_skill_window=window
	if _skill_window==null or not is_instance_valid(_coordinates):return _window_problem("skill_window")
	_cancel_native_buttons()
	return _skill_window.open(_coordinates)

func skill_window() -> RefCounted:
	return _skill_window

func skill_window_is_open() -> bool:
	return _skill_window!=null and (_skill_window.is_open() or _skill_window.detail_is_open())

func original_skill_detail_available() -> bool:
	return _skill_window!=null and _skill_window.original_detail_available() and is_instance_valid(_coordinates)

func show_original_skill_detail(record: Dictionary) -> bool:
	var hud: Node=_hud.get_ref() if _hud!=null else null
	if not is_instance_valid(hud) or not original_skill_detail_available():return false
	var workspace: Control=hud.workspace
	var restore: Callable=func() -> void:
		if is_instance_valid(hud) and is_instance_valid(workspace):
			workspace.show()
			hud._sync_screen_focus()
	var result: Dictionary=_skill_window.open_original_detail(_coordinates,record,restore)
	if not result.get("ok",false):return false
	_cancel_native_buttons()
	workspace.hide()
	hud._sync_screen_focus()
	return true

## The original skill viewport's current hit owns one physical gesture.
func skill_window_hit_at(viewport_point: Vector2) -> Dictionary:
	return _skill_window.hit_at(viewport_point) if skill_window_is_open() else {}

func skill_window_gesture_is_live(epoch: int) -> bool:
	return _skill_window!=null and _skill_window.gesture_is_live(epoch)

func skill_window_gesture_tap(epoch: int, skill_id: String, release: Vector2, open_detail: bool = false) -> void:
	if _skill_window!=null:_skill_window.tap_from_pointer(epoch,skill_id,release,_coordinates if open_detail else null)

func skill_window_gesture_scroll(epoch: int, delta_y: float) -> void:
	if _skill_window!=null:_skill_window.scroll_from_pointer(epoch,delta_y)

func close_skill_window() -> void:
	if skill_window_is_open():
		_cancel_native_buttons()
		_skill_window.close()

## --- Original 523 사망 복구 window (source_main_death_window, scripts/death)
const DeathWindow=preload("res://scripts/ui/original_ui/source_main_death_window.gd")
var _death_window: RefCounted

func try_open_death_window(service: Object) -> Dictionary:
	var hud: Node=_hud.get_ref() if _hud!=null else null
	if _death_window==null and _pack!=null and hud!=null:
		var window=DeathWindow.new()
		var configured: Dictionary=window.configure(_pack,hud)
		_window_problems["death_window"]=configured
		if configured.get("ok",false):
			window.closed.connect(func() -> void:
				if hud.has_method("_close_workspace"):hud.call("_close_workspace"))
			_death_window=window
	if _death_window==null or not is_instance_valid(_coordinates):return _window_problem("death_window")
	_cancel_native_buttons()
	return _death_window.open(_coordinates,service)

func death_window() -> RefCounted:
	return _death_window

func death_window_is_open() -> bool:
	return _death_window!=null and _death_window.is_open()

func close_death_window() -> void:
	if death_window_is_open():
		_cancel_native_buttons()
		_death_window.close()

## --- Original 523 사망 패널티 popup (source_main_death_popup, scripts/death)
const DeathPopup=preload("res://scripts/ui/original_ui/source_main_death_popup.gd")
var _death_popup: RefCounted

func try_open_death_popup(service: Object) -> Dictionary:
	var hud: Node=_hud.get_ref() if _hud!=null else null
	if _death_popup==null and _pack!=null and hud!=null:
		var popup=DeathPopup.new()
		var configured: Dictionary=popup.configure(DeathPopup.pack(),hud,_design_size)
		_window_problems["death_popup"]=configured
		if configured.get("ok",false):_death_popup=popup
	if _death_popup==null or not is_instance_valid(_coordinates):return _window_problem("death_popup")
	_cancel_native_buttons()
	return _death_popup.open(_coordinates,service)

func death_popup() -> RefCounted:
	return _death_popup

func death_popup_is_open() -> bool:
	return _death_popup!=null and _death_popup.is_open()

func close_death_popup() -> void:
	if death_popup_is_open():
		_cancel_native_buttons()
		_death_popup.close()

## --- Original 523 재료 아이템 출처 popup (source_main_acquisition_popup)
var _acquisition_popup: RefCounted

func try_open_acquisition(world: Node, item_class_id: int, item_name: String="", blessing_recipe: String="", recipe_links: Array[Dictionary]=[]) -> Dictionary:
	var hud: Node=_hud.get_ref() if _hud!=null else null
	if _acquisition_popup==null and _pack!=null and hud!=null:
		var popup=(load("res://scripts/ui/original_ui/source_main_acquisition_popup.gd") as Script).new()
		if popup.configure(_pack,hud).get("ok",false):_acquisition_popup=popup
	if _acquisition_popup==null or not is_instance_valid(_coordinates):return _fail("source_acquisition_popup_pack_scope_unavailable")
	_cancel_native_buttons()
	return _acquisition_popup.open(_coordinates,world,item_class_id,item_name,blessing_recipe,recipe_links)

func acquisition_is_open() -> bool:
	return _acquisition_popup!=null and _acquisition_popup.is_open()

func close_acquisition() -> void:
	if acquisition_is_open():
		_cancel_native_buttons()
		_acquisition_popup.close()

## --- Original 523 혈맹 문장 선택 popup (source_main_emblem_window, world.emblem523)
var _emblem_window: RefCounted

func try_open_emblem_window(world: Node) -> Dictionary:
	var hud: Node=_hud.get_ref() if _hud!=null else null
	if _emblem_window==null and _pack!=null and hud!=null:
		var window=(load("res://scripts/ui/original_ui/source_main_emblem_window.gd") as Script).new()
		if window.configure(_pack,hud).get("ok",false):
			window.closed.connect(func() -> void:
				if hud.has_method("_close_workspace"):hud.call("_close_workspace"))
			_emblem_window=window
	if _emblem_window==null or not is_instance_valid(_coordinates):return _fail("source_emblem_window_pack_scope_unavailable")
	_cancel_native_buttons()
	return _emblem_window.open(_coordinates,world)

func emblem_window_is_open() -> bool:
	return _emblem_window!=null and _emblem_window.is_open()

func close_emblem_window() -> void:
	if emblem_window_is_open():
		_cancel_native_buttons()
		_emblem_window.close()

## --- Original 523 feature windows (source_main_window_kit subclasses), by key.
## Load the selected script when the feature is requested; none of these
## windows is needed to prepare the game scene or play on the field.
const FEATURE_WINDOW_PATHS={
	"card_collection":"res://scripts/ui/original_ui/source_main_card_collection_window.gd",
	"card_fusion":"res://scripts/ui/original_ui/source_main_card_fusion_window.gd",
	"option_awakening":"res://scripts/ui/original_ui/source_main_option_awakening_window.gd",
	"awakening_result":"res://scripts/ui/original_ui/source_main_awakening_result_window.gd",
	"card_awakening":"res://scripts/ui/original_ui/source_main_card_awakening_window.gd",
	"titles":"res://scripts/ui/original_ui/source_main_title_window.gd",
	"half_elixir":"res://scripts/ui/original_ui/source_main_half_elixir_window.gd",
	"stat_points":"res://scripts/ui/original_ui/source_main_stat_window.gd",
	"monsterbook":"res://scripts/ui/original_ui/source_main_monsterbook_window.gd",
	"totems":"res://scripts/ui/original_ui/source_main_totem_window.gd",
	"card_dispatch":"res://scripts/ui/original_ui/source_main_card_dispatch_window.gd",
	"doll_explore":"res://scripts/ui/original_ui/source_main_doll_explore_window.gd",
	"holy_altar":"res://scripts/ui/original_ui/source_main_holy_altar_window.gd",
	"item_book":"res://scripts/ui/original_ui/source_main_item_book_window.gd",
	"emblems":"res://scripts/ui/original_ui/source_main_symbol_window.gd",
	"guardians":"res://scripts/ui/original_ui/source_main_guardian_window.gd",
	"guardian_enchant":"res://scripts/ui/original_ui/source_main_guardian_enchant_window.gd",
	"weapon_mastery":"res://scripts/ui/original_ui/source_main_mastery_window.gd",
	"schedule":"res://scripts/ui/original_ui/source_main_schedule_window.gd",
	"clan_raid":"res://scripts/ui/original_ui/source_main_clan_raid_window.gd",
	"attendance":"res://scripts/ui/original_ui/source_main_attendance_window.gd",
	"post":"res://scripts/ui/original_ui/source_main_post_window.gd",
	"pass":"res://scripts/ui/original_ui/source_main_pass_window.gd",
	"pvp_book":"res://scripts/ui/original_ui/source_main_pvp_book_window.gd",
	"ranking":"res://scripts/ui/original_ui/source_main_ranking_window.gd",
	"mystery_card":"res://scripts/ui/original_ui/source_main_mystery_card_window.gd",
	"guardian_find":"res://scripts/ui/original_ui/source_main_guardian_find_window.gd",
	"buff_info":"res://scripts/ui/original_ui/source_main_buff_info_window.gd",
	"gender_change":"res://scripts/ui/original_ui/source_main_gender_window.gd",
	"oman_tower":"res://scripts/ui/original_ui/source_main_oman_tower_window.gd",
	"currency_info":"res://scripts/ui/original_ui/source_main_currency_window.gd",
	"skill_cards":"res://scripts/ui/original_ui/source_main_skill_card_window.gd",
	"memory_places":"res://scripts/ui/original_ui/source_main_memory_window.gd",
	"card_change":"res://scripts/ui/original_ui/source_main_card_change_window.gd",
	"fusion_result":"res://scripts/ui/original_ui/source_main_fusion_result_window.gd",
	"forge":"res://scripts/ui/original_ui/source_main_forge_window.gd",
	"reward_select":"res://scripts/ui/original_ui/source_main_reward_select_window.gd",
	"offline_reward":"res://scripts/ui/original_ui/source_main_offline_reward_window.gd",
	"craft_result":"res://scripts/ui/original_ui/source_main_craft_result_window.gd",
	"quick_change":"res://scripts/ui/original_ui/source_main_quick_change_window.gd",
	"quick_summon":"res://scripts/ui/original_ui/source_main_quick_summon_window.gd",
	"box_probability":"res://scripts/ui/original_ui/source_main_box_probability_window.gd",
	"trade":"res://scripts/ui/original_ui/source_main_trade_window.gd",
	"options":"res://scripts/ui/original_ui/source_main_option_window.gd",
	"card_gacha_result":"res://scripts/ui/original_ui/source_main_card_gacha_window.gd",
	"gacha_craft":"res://scripts/ui/original_ui/source_main_gacha_craft_window.gd",
	"combat_log":"res://scripts/ui/original_ui/source_main_combat_log.gd",
	"elf_defense":"res://scripts/ui/original_ui/source_main_elf_defense_window.gd",
	"siege":"res://scripts/ui/original_ui/source_main_siege_window.gd",
}
var _feature_windows: Dictionary={}
var _awakening_review_pack: RefCounted
var _awakening_review_owner: WeakRef

func awakening_review(parent: Control, title: String, body: String, accept: Callable) -> Control:
	if _pack == null: return null
	if _awakening_review_owner == null or _awakening_review_owner.get_ref() != _pack:
		var source := preload("res://scripts/ui/original_ui/source_awakening_result_pack.gd")
		_awakening_review_pack = source.resolve(_pack, source.REVIEW)
		_awakening_review_owner = weakref(_pack) if _awakening_review_pack != null else null
	if _awakening_review_pack == null: return null
	var dialog := preload("res://scripts/ui/original_ui/source_main_awakening_review.gd").new()
	parent.add_child(dialog)
	if dialog.configure(_awakening_review_pack, _design_size, title, body, accept): return dialog
	dialog.free()
	return null

## Opens feature window `key` (its open(parent, ...args)); {handled:false} without its pack members.
func try_open_feature_window(key: String, args: Array=[]) -> Dictionary:
	if not FEATURE_WINDOW_PATHS.has(key):return _fail("source_feature_window_unknown")
	var configured: Dictionary=_configure_feature_window(key)
	if not configured.get("ok",false):return configured
	close_feature_windows(key)
	_cancel_native_buttons()
	var result: Dictionary=_feature_windows[key].callv("open",[_coordinates]+args)
	return result

## --- Original 523 boss overhead mark (source_main_boss_overhead)
const BossOverhead=preload("res://scripts/ui/original_ui/source_main_boss_overhead.gd")

## A live boss may use the lowest authored mark when it has no mapped rank.
func boss_overhead(npc_class_id: int, allow_unranked_boss: bool = false) -> Node2D:
	if _pack==null:return null
	var node: String=BossOverhead.resource_name(npc_class_id)
	if node.is_empty() and allow_unranked_boss: node=BossOverhead.UNRANKED_BOSS_MARK
	if node.is_empty():return null
	var mark: Node2D=_take_boss_mark(node)
	if mark!=null:
		if BossOverhead.start(mark).get("ok",false):return mark
		mark.queue_free()
	var built: Dictionary=BossOverhead.build(_pack,node)
	if built.get("ok",false):(built.scene as Node2D).set_meta("boss_mark_rank",node)
	return built.scene if built.get("ok",false) else null

## Building a mark reads and assembles its whole original scene (15-19 ms on a
## PC, the largest part of a boss's spawn frame). A mark whose boss is gone is
## kept here, stopped and hidden, for the next boss of the same rank.
const BOSS_MARKS_KEPT: int=4
var _boss_marks: Node2D
var _boss_marks_pack: RefCounted

func _boss_mark_shelf() -> Node2D:
	if not is_instance_valid(_boss_marks):
		if not is_instance_valid(_coordinates):return null
		_boss_marks=Node2D.new()
		_boss_marks.name="BossMarkShelf"
		_boss_marks.visible=false
		_boss_marks.process_mode=Node.PROCESS_MODE_DISABLED
		_coordinates.add_child(_boss_marks)
	if not is_same(_boss_marks_pack,_pack):
		for old: Node in _boss_marks.get_children():old.queue_free()
		_boss_marks_pack=_pack
	return _boss_marks

func _take_boss_mark(rank: String) -> Node2D:
	var shelf: Node2D=_boss_mark_shelf()
	if shelf==null:return null
	for mark: Node in shelf.get_children():
		if not mark.is_queued_for_deletion() and mark.get_meta("boss_mark_rank","")==rank:
			shelf.remove_child(mark)
			return mark
	return null

## Takes back a mark that boss_overhead() handed out. True when it is kept.
func return_boss_overhead(mark: Node2D) -> bool:
	var rank: String=str(mark.get_meta("boss_mark_rank",""))
	var shelf: Node2D=_boss_mark_shelf()
	if rank.is_empty() or shelf==null:return false
	var kept: int=0
	for other: Node in shelf.get_children():
		if other.get_meta("boss_mark_rank","")==rank and not other.is_queued_for_deletion():kept+=1
	if kept>=BOSS_MARKS_KEPT:return false
	if mark.get_parent()!=null:mark.get_parent().remove_child(mark)
	BossOverhead.rest(mark)
	shelf.add_child(mark)
	return true

## One mark of this NPC's rank ready on the shelf (map loading).
func prewarm_boss_overhead(npc_class_id: int) -> bool:
	if _pack==null:return false
	var rank: String=BossOverhead.resource_name(npc_class_id)
	if rank.is_empty():rank=BossOverhead.UNRANKED_BOSS_MARK
	var shelf: Node2D=_boss_mark_shelf()
	if shelf==null:return false
	for mark: Node in shelf.get_children():
		if mark.get_meta("boss_mark_rank","")==rank and not mark.is_queued_for_deletion():return false
	var built: Dictionary=BossOverhead.build(_pack,rank)
	if not built.get("ok",false):return false
	(built.scene as Node2D).set_meta("boss_mark_rank",rank)
	BossOverhead.rest(built.scene)
	shelf.add_child(built.scene)
	return true

## --- Original 523 level-up presentation (source_main_level_up, Hud_LevelUp)
var _level_up: RefCounted

## Plays the original level-up scene for `reached` with its LevelUpEffectDesc
## guidance rows; {handled:false} when the UI pack lacks Hud_LevelUp.
func play_level_up(reached: int, guidance: Array[Dictionary]) -> Dictionary:
	var ready: Dictionary=_level_up_window()
	if not ready.get("ok",false):return ready
	return _level_up.play_level_up(_coordinates,reached,guidance)

## Builds the level-up scene hidden ahead of the first level-up (loading).
func prewarm_level_up() -> Dictionary:
	var ready: Dictionary=_level_up_window()
	if not ready.get("ok",false):return ready
	return _level_up.prewarm(_coordinates)

func _level_up_window() -> Dictionary:
	var hud: Node=_hud.get_ref() if _hud!=null else null
	if _pack==null or hud==null or not is_instance_valid(_coordinates):return _fail("source_level_up_host_unavailable")
	if _level_up==null:
		var candidate=(load("res://scripts/ui/original_ui/source_main_level_up.gd") as Script).new()
		var configured: Dictionary=candidate.configure(_pack,hud)
		if not configured.get("ok",false):return configured
		_level_up=candidate
	return {"ok":true}

## Opens feature window `key` over the open ones (a result popup such as
## 합성 결과 over the card fusion window); other windows stay open.
func try_open_overlay_window(key: String, args: Array=[]) -> Dictionary:
	if not FEATURE_WINDOW_PATHS.has(key):return _fail("source_feature_window_unknown")
	var configured: Dictionary=_configure_feature_window(key)
	if not configured.get("ok",false):return configured
	return _feature_windows[key].callv("open",[_coordinates]+args)

## Configures feature window `key` once (its pack members); opens nothing.
func _configure_feature_window(key: String) -> Dictionary:
	if key == "monsterbook" and not preload("res://scripts/monsterbook/monsterbook523_runtime.gd").progression_enabled(): return _fail("source_monsterbook_progression_paused")
	var hud: Node=_hud.get_ref() if _hud!=null else null
	if not _feature_windows.has(key) and _pack!=null and hud!=null:
		var started: int=FRAME_HITCH.now()
		var script := load(str(FEATURE_WINDOW_PATHS[key])) as Script
		FRAME_HITCH.detail("ui.window_script",started)
		if script == null or not script.can_instantiate(): return _fail("source_feature_window_script_unavailable")
		var window: RefCounted=script.new()
		var configured: Dictionary=window.configure(_pack,hud)
		if not configured.get("ok",false):return configured
		window.closed.connect(func() -> void:
			if hud.has_method("_close_workspace"):hud.call("_close_workspace"))
		_feature_windows[key]=window
	if not _feature_windows.has(key) or not is_instance_valid(_coordinates):return _fail("source_feature_window_pack_scope_unavailable")
	return {"ok":true}

## True when feature window `key` can mount (its members are in the pack).
func feature_window_available(key: String) -> bool:
	return FEATURE_WINDOW_PATHS.has(key) and _configure_feature_window(key).get("ok",false)

func feature_window(key: String) -> RefCounted:
	return _feature_windows.get(key)

## The windows that open their original 확률 popup over themselves; the 던전
## window's 오림 hero popup, the 작위 result letter, the 연마 result clip and
## the 숙련 roulette are modal the same way.
const PROBABILITY_OWNERS: Array[String]=["skill_cards","card_fusion","emblems","titles","card_change","forge","ranking","weapon_mastery"]

func _probability_owner() -> RefCounted:
	if _change_window!=null and _change_window.probability_scene()!=null:return _change_window
	for key: String in PROBABILITY_OWNERS:
		var window: Variant=_feature_windows.get(key)
		if window!=null and window.has_method("probability_scene") and window.probability_scene()!=null:return window
	if _dungeon_window!=null and _dungeon_window.probability_scene()!=null:return _dungeon_window
	if orim_result_is_open():return _orim_result_window
	# 오림의 흔적's card choice opens its 확률 and 시너지 popups the same way.
	if _orim_skill_window!=null and _orim_skill_window.probability_scene()!=null:return _orim_skill_window
	return _orim_run_hud if _orim_run_hud!=null and _orim_run_hud.probability_scene()!=null else null

## That popup's scene, null while it is closed.
func _probability_scene() -> Node2D:
	var owner: RefCounted=_probability_owner()
	return owner.probability_scene() if owner!=null else null

## The back key closes that popup before the window under it.
func close_probability_popup() -> bool:
	var owner: RefCounted=_probability_owner()
	if owner==null:return false
	_cancel_native_buttons()
	return owner.close_probability()

var _idle_release: RefCounted=preload("res://scripts/ui/original_ui/source_idle_release.gd").new()

## What closed windows left, given back behind the map loading screen.
func release_closed_windows() -> void:
	_idle_release.release_now(self)

func discard_parked_symbol(slice_release: bool=false) -> void:
	var symbol: RefCounted=feature_window("emblems")
	if symbol!=null:symbol.discard_parked_scene(slice_release)

func feature_window_is_open(key: String="") -> bool:
	# One named window: look it up instead of walking every window.
	if not key.is_empty():
		var window: Variant=_feature_windows.get(key)
		return window!=null and window.is_open()
	for name: String in _feature_windows:
		if (key.is_empty() or name==key) and _feature_windows[name].is_open():return true
	return false

## These full windows own their entries and never initiate a quickslot drag.
func modal_owns_pointer() -> bool:
	if _skill_window!=null and _skill_window.detail_is_open(): return true
	if clan_window_is_open() or store_window_is_open() or enchant_window_is_open() or production_window_is_open() or domination_window_is_open(): return true
	if _refine_window!=null and (_refine_window.chaos!=null or _refine_window.modal_input_scene()!=null):return true
	# A tap under these full-screen windows reached the quick slots.
	for key: String in ["guardian_find", "card_change", "card_fusion", "skill_cards", "card_awakening", "option_awakening", "awakening_result", "gacha_craft", "elf_defense"]:
		if feature_window_is_open(key): return true
	return false

## Refreshes an open feature window after its game state changed.
func refresh_feature_window(key: String) -> Dictionary:
	return _feature_windows[key].refresh() if feature_window_is_open(key) else {"ok":true,"handled":false}

## True while a feature window shows its own craft page: the finished craft
## stays there instead of opening the 제작 window.
func crafts_in_place() -> bool:
	for name: String in _feature_windows:
		var window: RefCounted=_feature_windows[name]
		if window.is_open() and window.has_method("crafts_in_place") and window.crafts_in_place():return true
	return false

func close_feature_windows(except: String="") -> void:
	for name: String in _feature_windows:
		if name!=except and _feature_windows[name].is_open():
			_cancel_native_buttons()
			_feature_windows[name].close()

## --- Original 523 질서의 연금 window (source_main_refine_window, scripts/refine523)
var _refine_window: RefCounted

func try_open_alchemy_window(world: Node) -> Dictionary:
	return try_open_refine_window(world,true)

func try_open_refine_window(world: Node, choose: bool=false) -> Dictionary:
	var hud: Node=_hud.get_ref() if _hud!=null else null
	if _refine_window==null and _pack!=null and hud!=null:
		var window=load("res://scripts/ui/original_ui/source_main_refine_window.gd").new()
		var configured: Dictionary=window.configure(_pack,hud)
		_window_problems["refine_window"]=configured
		if configured.get("ok",false):
			window.closed.connect(func() -> void:
				if hud.has_method("_close_workspace"):hud.call("_close_workspace"))
			_refine_window=window
	if _refine_window==null or not is_instance_valid(_coordinates):return _window_problem("refine_window")
	_cancel_native_buttons()
	return _refine_window.open_menu(_coordinates,world) if choose else _refine_window.open(_coordinates,world)

func refine_window() -> RefCounted:
	return _refine_window

func refine_window_is_open() -> bool:
	return _refine_window!=null and _refine_window.is_open()

func _refine_outcome_scene() -> Node2D:
	return _refine_window.outcome_input_scene() if _refine_window!=null else null

func cancel_refine_preview() -> bool:
	return _refine_window!=null and bool(_refine_window.dismiss_preview().closed)

func close_refine_window() -> void:
	if refine_window_is_open():
		_cancel_native_buttons()
		_refine_window.close()

## --- Original 523 던전 list window (source_main_dungeon_window; the rows,
## entry checks, confirmations and actions stay with the existing dungeon
## screen, source_dungeon_view, mounted in the hidden workspace)
var _dungeon_window: RefCounted

func try_open_dungeon_window(view: Object, tab: String="special", focus: int=0) -> Dictionary:
	var hud: Node=_hud.get_ref() if _hud!=null else null
	if _dungeon_window==null and _pack!=null and hud!=null:
		var window=(load("res://scripts/ui/original_ui/source_main_dungeon_window.gd") as Script).new()
		var configured: Dictionary=window.configure(_pack,hud)
		_window_problems["dungeon_window"]=configured
		if configured.get("ok",false):
			window.closed.connect(func() -> void:
				if hud.has_method("_close_workspace"):hud.call("_close_workspace"))
			_dungeon_window=window
	if _dungeon_window==null or not is_instance_valid(_coordinates):return _window_problem("dungeon_window")
	_cancel_native_buttons()
	return _dungeon_window.open(_coordinates,view,tab,focus)

func dungeon_window() -> RefCounted:
	return _dungeon_window

func dungeon_window_is_open() -> bool:
	return _dungeon_window!=null and _dungeon_window.is_open()

func refresh_dungeon_window() -> Dictionary:
	return _dungeon_window.refresh() if dungeon_window_is_open() else {"ok":true,"handled":false}

func close_dungeon_window() -> void:
	if dungeon_window_is_open():
		_cancel_native_buttons()
		_dungeon_window.close()

## --- Original 523 NPC 상점 window (source_main_store_window; the talking
## NPC's original merchant goods, quotes and payment stay with world.source_shop)
var _store_window: RefCounted

func try_open_store_window(npc_id: String) -> Dictionary:
	var hud: Node=_hud.get_ref() if _hud!=null else null
	if _store_window==null and _pack!=null and hud!=null:
		var window=(load("res://scripts/ui/original_ui/source_main_store_window.gd") as Script).new()
		var configured: Dictionary=window.configure(_pack,hud)
		_window_problems["store_window"]=configured
		if configured.get("ok",false):
			window.closed.connect(func() -> void:
				if hud.has_method("_close_workspace"):hud.call("_close_workspace"))
			_store_window=window
	if _store_window==null or not is_instance_valid(_coordinates):return _window_problem("store_window")
	_cancel_native_buttons()
	return _store_window.open(_coordinates,npc_id)

func store_window() -> RefCounted:
	return _store_window

func store_window_is_open() -> bool:
	return _store_window!=null and _store_window.is_open()

func refresh_store_window() -> Dictionary:
	return _store_window.refresh() if store_window_is_open() else {"ok":true,"handled":false}

func close_store_window() -> void:
	if store_window_is_open():
		_cancel_native_buttons()
		_store_window.close()

## --- Original 523 창고 window (source_main_storage_window; the rows,
## confirmation and transfers stay with renewal_warehouse and the world)
var _storage_window: RefCounted

func try_open_storage_window(screen: Object) -> Dictionary:
	var hud: Node=_hud.get_ref() if _hud!=null else null
	if _storage_window==null and _pack!=null and hud!=null:
		var window=(load("res://scripts/ui/original_ui/source_main_storage_window.gd") as Script).new()
		var configured: Dictionary=window.configure(_pack,hud)
		_window_problems["storage_window"]=configured
		if configured.get("ok",false):
			window.closed.connect(func() -> void:
				if hud.has_method("_close_workspace"):hud.call("_close_workspace"))
			_storage_window=window
	if _storage_window==null or not is_instance_valid(_coordinates):return _window_problem("storage_window")
	_cancel_native_buttons()
	return _storage_window.open(_coordinates,screen)

func storage_window() -> RefCounted:
	return _storage_window

func storage_window_is_open() -> bool:
	return _storage_window!=null and _storage_window.is_open()

func refresh_storage_window() -> Dictionary:
	return _storage_window.refresh() if storage_window_is_open() else {"ok":true,"handled":false}

## Bag items that changed outside the window; false: ask again later.
func follow_storage_bag(seen: Dictionary) -> bool:
	if storage_window_is_open() and not _native_buttons.is_capturing():_storage_window.drop_lost_press()
	return _storage_window.follow_bag(seen) if storage_window_is_open() else true

func close_storage_window() -> void:
	if storage_window_is_open():
		_cancel_native_buttons()
		_storage_window.close()

## --- Original 523 혈맹 window (source_main_clan_window; the local clan
## rules, quotes and saves stay in scripts/clan523)
var _clan_window: RefCounted

func try_open_clan_window(world: Node) -> Dictionary:
	var hud: Node=_hud.get_ref() if _hud!=null else null
	if _clan_window==null and _pack!=null and hud!=null:
		var window=load("res://scripts/ui/original_ui/source_main_clan_window.gd").new()
		var configured: Dictionary=window.configure(_pack,hud)
		_window_problems["clan_window"]=configured
		if configured.get("ok",false):
			window.closed.connect(func() -> void:
				if hud.has_method("_close_workspace"):hud.call("_close_workspace"))
			_clan_window=window
	if _clan_window==null or not is_instance_valid(_coordinates):return _window_problem("clan_window")
	_cancel_native_buttons()
	return _clan_window.open(_coordinates,world)

func clan_window() -> RefCounted:
	return _clan_window

func clan_window_is_open() -> bool:
	return _clan_window!=null and _clan_window.is_open()

func close_clan_window() -> void:
	if clan_window_is_open():
		_cancel_native_buttons()
		_clan_window.close()

## --- Original 523 상세 능력치 (source_main_stat_detail_window; the status
## sheet's groups and values over hud.character_state)
var _stat_detail_window: RefCounted

func try_open_stat_detail_window() -> Dictionary:
	var hud: Node=_hud.get_ref() if _hud!=null else null
	if _stat_detail_window==null and _pack!=null and hud!=null:
		var window=(load("res://scripts/ui/original_ui/source_main_stat_detail_window.gd") as Script).new()
		_window_problems["stat_detail_window"]=window.configure(_pack,hud)
		if _window_problems["stat_detail_window"].get("ok",false):_stat_detail_window=window
	if _stat_detail_window==null or not is_instance_valid(_coordinates):return _window_problem("stat_detail_window")
	_cancel_native_buttons()
	return _stat_detail_window.open(_coordinates)

func stat_detail_window() -> RefCounted:
	return _stat_detail_window

func stat_detail_window_is_open() -> bool:
	return _stat_detail_window!=null and _stat_detail_window.is_open()

func close_stat_detail_window() -> void:
	if stat_detail_window_is_open():
		_cancel_native_buttons()
		_stat_detail_window.close()

## --- Original 523 텔레포트 tab for 지역 이동 (source_main_teleport_window;
## destinations, prices and the move stay with the existing owners)
var _teleport_window: RefCounted
var _teleport_over_world_map: bool=false

func try_open_teleport_window(world: Node, from_world_map: bool=false) -> Dictionary:
	if from_world_map and not world_map_is_open():return _fail("source_hadin_world_map_not_open")
	var hud: Node=_hud.get_ref() if _hud!=null else null
	if _teleport_window==null and _pack!=null and hud!=null:
		var window=(load("res://scripts/ui/original_ui/source_main_teleport_window.gd") as Script).new()
		var configured: Dictionary=window.configure(_pack,hud)
		_window_problems["teleport_window"]=configured
		if configured.get("ok",false):
			window.closed.connect(_teleport_closed)
			_teleport_window=window
	if _teleport_window==null or not is_instance_valid(_coordinates):return _window_problem("teleport_window")
	_cancel_native_buttons()
	var opened: Dictionary=_teleport_window.open(_coordinates,world,from_world_map)
	if from_world_map and opened.get("handled",false):
		_teleport_over_world_map=true
		_world_map.set_hadin_open(true)
	return opened

func _teleport_closed(arrived: bool) -> void:
	if _teleport_over_world_map:
		_teleport_over_world_map=false
		if arrived:close_world_map()
		elif world_map_is_open():_world_map.set_hadin_open(false)
		return
	var hud: Node=_hud.get_ref() if _hud!=null else null
	if hud!=null and hud.has_method("_close_workspace"):hud.call("_close_workspace")

## A tab of the open map (하딘's window over it hands its other tabs back).
func world_map_tab(name: String) -> Dictionary:
	return _world_map._bindings.map_tab_pressed(name) if world_map_is_open() else _fail("source_world_map_not_open")

func back_from_hadin_map() -> bool:
	if not _teleport_over_world_map:return false
	close_teleport_window()
	return true

func teleport_window() -> RefCounted:
	return _teleport_window

func teleport_window_is_open() -> bool:
	return _teleport_window!=null and _teleport_window.is_open()

func close_teleport_window() -> void:
	if teleport_window_is_open():
		_cancel_native_buttons()
		_teleport_window.close()
	if _teleport_over_world_map:_teleport_closed(false)

## --- Original 523 제작 window (source_main_production_window; recipes,
## quotes, the confirmation and the craft stay with the existing owners)
var _production_window: RefCounted

func try_open_production_window(world: Node,focus_id: String="") -> Dictionary:
	var hud: Node=_hud.get_ref() if _hud!=null else null
	if _production_window==null and _pack!=null and hud!=null:
		var window=load("res://scripts/ui/original_ui/source_main_production_window.gd").new()
		var configured: Dictionary=window.configure(_pack,hud)
		_window_problems["production_window"]=configured
		if configured.get("ok",false):
			window.closed.connect(func() -> void:
				if hud.has_method("_close_workspace"):hud.call("_close_workspace"))
			_production_window=window
	if _production_window==null or not is_instance_valid(_coordinates):return _window_problem("production_window")
	_cancel_native_buttons()
	return _production_window.open(_coordinates,world,focus_id)

func production_window() -> RefCounted:
	return _production_window

func production_window_is_open() -> bool:
	return _production_window!=null and _production_window.is_open()

func refresh_production_window() -> Dictionary:
	return _production_window.refresh() if production_window_is_open() else {"ok":true,"handled":false}

## 메인 and an empty list show no amounts, and they are only built whole.
func follow_production_bag() -> Dictionary:
	return refresh_production_window() if production_window_is_open() and _production_window.tab()!="main" and not _production_window.selected().is_empty() else {"ok":true,"handled":false}

func close_production_window() -> void:
	if production_window_is_open():
		_cancel_native_buttons()
		_production_window.close()

## --- Original 523 장비 강화 window (source_main_enchant_window; the forge
## rules, confirmation and the world's roll stay the owners)
var _enchant_window: RefCounted

func _ensure_enchant_window() -> bool:
	var hud: Node=_hud.get_ref() if _hud!=null else null
	if _enchant_window==null and _pack!=null and hud!=null:
		var window=(load("res://scripts/ui/original_ui/source_main_enchant_window.gd") as Script).new()
		var configured: Dictionary=window.configure(_pack,hud)
		_window_problems["enchant_window"]=configured
		if configured.get("ok",false):
			window.closed.connect(func() -> void:
				if hud.has_method("_close_workspace"):hud.call("_close_workspace"))
			_enchant_window=window
	return _enchant_window!=null and is_instance_valid(_coordinates)

func try_open_enchant_window(scroll: String, candidates: Array, blessing: bool=false) -> Dictionary:
	if not _ensure_enchant_window():return _window_problem("enchant_window")
	_cancel_native_buttons()
	if _enchant_window.is_open():return _enchant_window.update(scroll,candidates,blessing)
	return _enchant_window.open(_coordinates,scroll,candidates,blessing)

func try_open_bag_item_enhancement(reference: String) -> Dictionary:
	if not _ensure_enchant_window():return _window_problem("enchant_window")
	_cancel_native_buttons()
	return _enchant_window.open(_coordinates,"",[],false,reference)

func try_open_smelt_window(offer:Dictionary)->Dictionary:
	if not _ensure_enchant_window():return _window_problem("enchant_window")
	_cancel_native_buttons()
	return _enchant_window.open_smelt(_coordinates,offer)

func try_open_element_management_window(offer: Dictionary) -> Dictionary:
	if not _ensure_enchant_window():return _window_problem("enchant_window")
	_cancel_native_buttons()
	return _enchant_window.open_element_management(_coordinates,offer)

func enchant_window() -> RefCounted:
	return _enchant_window

func enchant_window_is_open() -> bool:
	return _enchant_window!=null and _enchant_window.is_open()

func close_enchant_window() -> void:
	if enchant_window_is_open():
		_cancel_native_buttons()
		_enchant_window.close()

## --- Original 523 용해 confirmation (source_main_dissolve_popup)
var _dissolve_popup: RefCounted

func dissolve_confirm_available() -> bool:
	if _dissolve_popup==null and _pack!=null:
		var popup=(load("res://scripts/ui/original_ui/source_main_dissolve_popup.gd") as Script).new()
		_window_problems["dissolve_popup"]=popup.configure(_pack, _hud.get_ref() if _hud!=null else null)
		if _window_problems["dissolve_popup"].get("ok",false):_dissolve_popup=popup
	return _dissolve_popup!=null and is_instance_valid(_coordinates)

## Opens the original confirmation for `uids`; `on_finished` receives the
## existing dissolve transaction's result after 확인.
func try_open_dissolve_confirm(world: Node, uids: Array, on_finished: Callable=Callable(), solvent_reference: String="") -> Dictionary:
	if not dissolve_confirm_available():return _window_problem("dissolve_popup")
	for connection: Dictionary in _dissolve_popup.finished.get_connections():_dissolve_popup.finished.disconnect(connection.callable)
	if on_finished.is_valid():_dissolve_popup.finished.connect(on_finished,CONNECT_ONE_SHOT)
	_cancel_native_buttons()
	return _dissolve_popup.open(_coordinates,world,uids,solvent_reference)

func dissolve_confirm_is_open() -> bool:
	return _dissolve_popup!=null and _dissolve_popup.is_open()

func close_dissolve_confirm() -> void:
	if dissolve_confirm_is_open():_dissolve_popup.close()

## --- The original item information popup (source_main_item_tooltip):
## ToolTip_HudType_Right for the selected bag item, ToolTip_CommonType else.
var _item_tooltip: RefCounted

func try_open_item_tooltip(reference: String, title: String, item_class_id: int, grade_id: int, record: Dictionary={}, actions: Dictionary={}) -> Dictionary:
	if _item_tooltip==null and _pack!=null:
		var popup=(load("res://scripts/ui/original_ui/source_main_item_tooltip.gd") as Script).new()
		_window_problems["item_tooltip"]=popup.configure(_pack)
		if _window_problems["item_tooltip"].get("ok",false):_item_tooltip=popup
	if _item_tooltip==null or not is_instance_valid(_coordinates):return _window_problem("item_tooltip")
	return _item_tooltip.open(_coordinates,reference,title,item_class_id,grade_id,record,actions,_hud.get_ref(),_is_bag_selection(reference))

## The open original bag's selected entry: its information is the original
## bag tooltip (ToolTipScene Inventory_ToolTip_Layout), not the common popup.
## A touch on an equipped slot of the original CharacterInfo_All (the
## original client's ToolTipScene CharacterInfo_ToolTip_Layout) shows the
## same full bag detail for that worn physical item. The pack holds no
## ToolTip_HudType_Left (that layout's member), so the bag's own
## ToolTip_HudType_Right stands in at its authored place.
func _is_bag_selection(reference: String) -> bool:
	var hud: Object=_hud.get_ref() if _hud!=null else null
	var bag: Variant=hud.get("lineage_inventory_ui") if hud!=null else null
	if character_is_open() and not inventory_is_open() and bag is Object and is_instance_valid(bag) and not reference.is_empty() and str(bag.get("selected_item"))==reference and _is_equipped_reference(hud,reference):return true
	return inventory_is_open() and bag is Object and is_instance_valid(bag) and not reference.is_empty() and str(bag.get("selected_item"))==reference

static func _is_equipped_reference(hud: Object, reference: String) -> bool:
	var id: String=reference.get_slice("@@@",1) if reference.contains("@@@") else ""
	var state: Variant=hud.get("character_state") if hud!=null else null
	var worn: Variant=state.get("equipped_items") if state is Dictionary else null
	if id.is_empty() or not worn is Dictionary:return false
	for record: Variant in worn.values():
		if record is Dictionary and str(record.get("instance_id",""))==id and str(record.get("name",""))==reference.get_slice("@@@",0):return true
	return false

func item_tooltip_is_open() -> bool:
	return _item_tooltip!=null and _item_tooltip.is_open()

func item_tooltip() -> RefCounted:
	return _item_tooltip

func close_item_tooltip() -> void:
	if item_tooltip_is_open():_item_tooltip.close()

## --- Bag item -> floor (source_main_drop_popup: Common_Calculator quantity,
## then Common_MessageBox_Dissolution confirmation). `on_confirm(count)`.
var _drop_popup: RefCounted

func _prepare_quantity_popup() -> bool:
	if _drop_popup==null and _pack!=null:
		var popup=(load("res://scripts/ui/original_ui/source_main_drop_popup.gd") as Script).new()
		_window_problems["drop_popup"]=popup.configure(_pack, _hud.get_ref() if _hud!=null else null)
		if _window_problems["drop_popup"].get("ok",false):_drop_popup=popup
	if _drop_popup==null or not is_instance_valid(_coordinates):return false
	_cancel_native_buttons()
	return true

func try_open_drop_confirm(item_name: String, item_class_id: int, maximum: int, on_confirm: Callable, permanent_delete: bool=false) -> Dictionary:
	if not _prepare_quantity_popup(): return _window_problem("drop_popup")
	return _drop_popup.open(_coordinates,item_name,item_class_id,maximum,on_confirm,permanent_delete)

func try_open_storage_transfer(item_name: String, record: Dictionary, maximum: int, on_confirm: Callable, direction: String, can_confirm: Callable=Callable(), panel: Control=null) -> Dictionary:
	if not storage_window_is_open():
		var owner: Variant=_hud.get_ref() if _hud!=null else null
		if not is_instance_valid(owner) or not is_instance_valid(panel) or not panel.is_visible_in_tree() or owner.active_section!="warehouse" or owner.transaction_view!=panel:
			return _window_problem("drop_popup")
	if not _prepare_quantity_popup():return _window_problem("drop_popup")
	if _drop_popup.is_open():return {"ok":true,"handled":true}
	return _drop_popup.open_storage(_coordinates,item_name,record,maximum,on_confirm,direction,can_confirm)

func try_open_quantity(maximum: int, selected: Callable) -> Dictionary:
	if not _prepare_quantity_popup(): return _window_problem("drop_popup")
	if _drop_popup.is_open(): return {"ok":true,"handled":true}
	return _drop_popup.open(_coordinates,"",0,maximum,selected,false,true)

func drop_confirm_is_open() -> bool:
	return _drop_popup!=null and _drop_popup.is_open()

func drop_confirm_popup() -> RefCounted:
	return _drop_popup

func close_drop_confirm() -> void:
	if drop_confirm_is_open():_drop_popup.close()

## --- Original 523 오림의 흔적 skill choice (source_main_orim_skill_window)
var _orim_skill_window: RefCounted

## Shows the original level-up card choice for the current Orim offer (closes
## it without one). Not handled -> the caller keeps its own controls.
func show_orim_skill_choice(world: Node) -> Dictionary:
	if _orim_skill_window==null and _pack!=null:
		var window=(load("res://scripts/ui/original_ui/source_main_orim_skill_window.gd") as Script).new()
		_window_problems["orim_skill_window"]=window.configure(_pack)
		if _window_problems["orim_skill_window"].get("ok",false):_orim_skill_window=window
	if _orim_skill_window==null or not is_instance_valid(_coordinates):return _window_problem("orim_skill_window")
	return _orim_skill_window.show(_coordinates,world)

func orim_skill_choice_is_open() -> bool:
	return _orim_skill_window!=null and _orim_skill_window.is_open()

func close_orim_skill_choice() -> void:
	if _orim_skill_window!=null:_orim_skill_window.close()

## --- Original 523 result of an ended 오림의 흔적 run (source_main_orim_result_window)
var _orim_result_window: RefCounted

## False without the original scenes: the caller keeps its message.
func orim_result_ready() -> bool:
	if _orim_result_window==null and _pack!=null:
		var window=(load("res://scripts/ui/original_ui/source_main_orim_result_window.gd") as Script).new()
		_window_problems["orim_result_window"]=window.configure(_pack,_hud.get_ref())
		if _window_problems["orim_result_window"].get("ok",false):_orim_result_window=window
	return _orim_result_window!=null and is_instance_valid(_coordinates)

## `result`: dungeon_play.orim_result. `closed` runs once, when the player closes it.
func show_orim_result(result: Dictionary, closed: Callable) -> Dictionary:
	if not orim_result_ready():return _window_problem("orim_result_window")
	return _orim_result_window.open(_coordinates,result,closed)

func orim_result_is_open() -> bool:
	return _orim_result_window!=null and _orim_result_window.is_open()

func close_orim_result() -> void:
	if orim_result_is_open():_orim_result_window.close()

## --- The screen of a running 오림의 흔적 (source_orim_run_hud) -----------------
## While it is on, the parts of the HUD that the original screen lies over or
## that do nothing in the run are not drawn (TWILIGHT 근사: no 523 table lists
## them; the original help picture Img_Tooltip_TracesOrim02 "자동으로 스킬 시전!
## 이동만 조작 가능!" shows the skill slots in the place of the quick slots and no
## combat button). Only the drawing changes: quick slot contents, settings and
## every rule stay as they are, and all of it comes back when the run ends.
const OrimRunHud=preload("res://scripts/ui/original_ui/source_orim_run_hud.gd")
var _orim_run_hud: RefCounted
var _orim_run: bool=false
var _orim_vitals: Dictionary={}
## TWILIGHT's own parts hidden with them: [[weakref, property, value before]].
var _orim_hidden: Array=[]

## `info`: dungeon_play.orim_status() of the running run, {} without one.
## Not handled -> the caller keeps its own panel.
func show_orim_run(world: Node, info: Dictionary) -> Dictionary:
	if not is_instance_valid(_coordinates) or _pack==null:return {"ok":false,"handled":false}
	if _orim_run_hud==null:
		if info.is_empty():return {"ok":true,"handled":false}
		_orim_run_hud=OrimRunHud.new()
		_orim_run_hud.configure(_pack)
	var on: bool=_orim_run_hud.update(_coordinates,world,info)
	if on!=_orim_run:
		_orim_run=on
		_orim_vitals={}
		_apply_orim_run()
	if on:_show_orim_vitals(info)
	return {"ok":on,"handled":on,"code":_orim_run_hud.problem}

func orim_run_is_shown() -> bool:
	return _orim_run

## True when the hero's cut-in says the entry's words a little later.
func orim_cut_in_takes(words: String) -> bool:
	return _orim_run and _orim_run_hud.cut_in.takes(words)

## The hero's own HP and SP in the HUD's gauges. SP is the constant of
## OrimsTrailCharacter.Sp: no table says what spends it.
func _show_orim_vitals(info: Dictionary) -> void:
	var shown: Dictionary={"hp":int(info.hp),"max_hp":int(info.max),"mp":int(info.get("sp",0)),"max_mp":int(info.get("sp",0)),"level":0}
	if shown==_orim_vitals or not is_instance_valid(_char_scene):return
	_orim_vitals=shown
	_char_result=Vitals.refresh_char_info(_char_scene,shown,Vitals.CharField.HP|Vitals.CharField.MP,_char_result.get("values",{}))

## Also called by every part of the HUD that is mounted while a run is shown.
func _apply_orim_run() -> void:
	var shown: bool=not _orim_run
	if _combat!=null and is_instance_valid(_combat_scene):_combat.hold_actions(_combat_scene,_orim_run)
	if _quickslot_view!=null:_quickslot_view.set_shown(shown)
	for scene: Variant in [_wallet_scene,_blessing_scene]:
		if is_instance_valid(scene):scene.visible=shown
	if is_instance_valid(_map_name_scene) and _map_name_scene.source_nodes.has(MainMap.CHANGE_CARD_PROJECT):_map_name_scene.set_bound_visible(MainMap.CHANGE_CARD_PROJECT,shown)
	if is_instance_valid(_char_scene):
		var badge: Variant=_char_scene.source_nodes.get(Vitals.CLASS_PROJECT)
		if is_instance_valid(badge):badge.visible=shown or not _orim_run_hud.has_portrait()
		if shown:_char_result=Vitals.refresh_char_info(_char_scene,_char_values)
	for entry: Array in _orim_hidden:
		var control: Object=entry[0].get_ref()
		if control!=null:control.set_indexed(entry[1],entry[2])
	_orim_hidden.clear()
	var hud: Node=_hud.get_ref() if _hud!=null else null
	if shown or hud==null:return
	var layer: Variant=hud.get("v20_layer")
	# The page numbers of the quick slots, the potion beside the HP gauge and the
	# combat log (its text only: its visibility is a setting).
	for part: Array in [[layer.get_node_or_null("Quickslots") if layer is Node else null,"visible",false],[hud.get("v20_potion_button"),"visible",false],
			[hud.get("v20_potion_count"),"visible",false],[hud.get("log_label"),"self_modulate:a",0.0]]:
		if not part[0] is CanvasItem or not is_instance_valid(part[0]):continue
		_orim_hidden.append([weakref(part[0]),NodePath(part[1]),part[0].get_indexed(NodePath(part[1]))])
		part[0].set_indexed(NodePath(part[1]),part[2])

## --- Original 523 menu tiles (source_main_menu_tiles): picture only.
var _menu_tiles: RefCounted
var _full_menu_shell: Node2D

## Original Hud_TopMenu's open tray. The owner's existing scroll and item
## routes mount into its measured ListView rectangle; no synthetic menu
## border, tabs or close icon are drawn on top of this source branch.
func full_menu_shell(on_close: Callable) -> Dictionary:
	if _pack==null or _pack.manifest.get("files",{}).get(MainMenu.MEMBER,{}).get("sha256")!=MainMenu.SHA256:
		return _fail("source_full_menu_identity_mismatch")
	const BG: int=39228
	const DECOR: int=38104
	const LIST: int=35788
	const CLOSE: int=MainMenu.ALL_OFF
	var scene:=Scene.new()
	var scope: Array[int]=[BG,DECOR,LIST,CLOSE]
	var built: Dictionary=scene.configure_project(_pack,MAIN,MainMenu.MAIN_PROJECT,{
		LIST:{"role":"source_list","row_offsets":[],"visible":true},
		CLOSE:{"role":"button","activate":on_close,"visible":true}},scope)
	if not built.get("ok",false) or not scene.play("Ani_On").get("ok",false):
		scene.free()
		return _fail(str(built.get("error","source_full_menu_original_open_clip_missing")))
	# The authored setup is transparent at frame 0. Show the actual open
	# endpoint before enabling input rather than re-creating the art or animation.
	scene.seek_frame(30)
	scene.stop()
	var bg: Rect2=_full_menu_node_rect(scene,BG)
	var list: Rect2=_full_menu_node_rect(scene,LIST)
	var close: Rect2=_full_menu_node_rect(scene,CLOSE)
	if not bg.has_area() or list.size!=Vector2(350,470) or not bg.encloses(list) or not close.has_area():
		scene.free()
		return _fail("source_full_menu_original_bounds_invalid")
	var shell: Rect2=bg.merge(close)
	_full_menu_shell=scene
	scene.name="OriginalFullMenuShell"
	scene.z_index=-1
	scene.position=-shell.position
	return {"ok":true,"member":MainMenu.MEMBER,"scene":scene,"source_rect":shell,
		"coordinates":_coordinates,"list_rect":Rect2(list.position-shell.position,list.size)}

func sync_full_menu_header(opened: bool) -> void:
	if not is_instance_valid(_menu_scene) or not is_instance_valid(_full_menu_shell): return
	var into_tray: bool = opened and _full_menu_shell.is_visible_in_tree()
	var trigger: Node2D = _full_menu_shell.source_nodes.get(MainMenu.ALL_OFF) if into_tray else _menu_scene.source_nodes.get(MainMenu.ALL)
	if not is_instance_valid(trigger): return
	var header: Node = trigger.get_parent()
	# In Hud_TopMenu these four groups are siblings above MenuBG. Move the
	# already bound nodes with their local transforms and live notice/status.
	for offset: int in MainMenu.HEADER_GROUPS:
		var icon: Node2D = _menu_scene.source_nodes.get(offset)
		if is_instance_valid(icon) and icon.get_parent() != header:
			icon.reparent(header,false)

static func _full_menu_node_rect(scene: Node2D, offset: int) -> Rect2:
	var node: Node2D=scene.source_nodes.get(offset)
	if not is_instance_valid(node) or not node.visible:return Rect2()
	var origin: Node2D=node.get_node_or_null("SourceContentOrigin")
	if not is_instance_valid(origin):return Rect2()
	var extent: Array=node.get_meta("source_size",[0,0])
	var relative: Transform2D=scene.global_transform.affine_inverse()*origin.global_transform
	return (relative*Rect2(Vector2(0,-float(extent[1])),Vector2(float(extent[0]),float(extent[1])))).abs()

## These actions have real HUD buttons, but no client MainMenu_* tile
## in ui44. Reuse the mounted normal-state pixels and their original material,
## never a guessed file, newly decoded atlas or homemade icon.
const MENU_HUD_ACTIONS: Dictionary={"inventory":MainMenu.INVENTORY,"skills":MainMenu.SKILL,"quests":MainMenu.QUEST,"shop":MainMenu.STORE}
func menu_action_art(section: String) -> Dictionary:
	if section == "auto":
		return _auto_pad_art()
	if section == "schedule" and _pack!=null:
		const SCHEDULE_ICON: Dictionary={"path":"Hud_Menu_Schedule0.png","plistFile":"UI_Resource/Atlas_Hud.plist","resourceType":1}
		var texture: Texture2D=_pack.texture(SCHEDULE_ICON,true)
		if texture!=null:
			return {"texture":texture,"material":preload("res://scripts/ui/original_ui/source_material.gd").original_default(texture)}
	if not MENU_HUD_ACTIONS.has(section) or not is_instance_valid(_menu_scene) or _menu_scene.get("source_member")!=MainMenu.MEMBER:return {}
	var authored:Variant=_menu_scene.source_nodes.get(MENU_HUD_ACTIONS[section])
	if not is_instance_valid(authored) or not authored.has_meta("source_button"):return {}
	var button:Node=authored.get_meta("source_button")
	var normal:Variant=button.states.get("normal")
	if not normal is TextureRect or normal.texture==null or normal.material==null:return {}
	return {"texture":normal.texture,"material":normal.material,"member":MainMenu.MEMBER,"offset":MENU_HUD_ACTIONS[section]}

## The AUTO hit button is transparent. The authored sibling Sprite is the
## actual original icon, not the touch target or the separate effect layer.
func _auto_pad_art() -> Dictionary:
	if not is_instance_valid(_combat_scene) or _combat_scene.get("source_member")!=Combat.PAD:return {}
	const AUTO_SOURCE_ICON: int=29664
	var node: Variant=_combat_scene.source_nodes.get(AUTO_SOURCE_ICON)
	if not is_instance_valid(node) or not node.has_meta("source_sprite"):return {}
	var art: Variant=node.get_meta("source_sprite")
	if not art is Sprite2D or art.texture==null or art.material==null:return {}
	return {"texture":art.texture,"material":art.material,"member":Combat.PAD,"offset":AUTO_SOURCE_ICON}

## Reuse the already mounted jewel sprite immediately preceding JEWEL_TEXT
## in the SHA-pinned Hud_PayLayout. No per-kill asset resolution.
func wallet_diamond_texture() -> Texture2D:
	if not is_instance_valid(_wallet_scene) or _wallet_scene.get("source_member") != Wallet.MEMBER: return null
	var node: Node = _wallet_scene.source_nodes.get(6244)
	if not is_instance_valid(node) or not node.has_meta("source_sprite"): return null
	var art: Variant = node.get_meta("source_sprite")
	return art.texture if art is Sprite2D else null

func menu_tile(section: String) -> Dictionary:
	if _menu_tiles==null and _pack!=null:
		var tiles=(load("res://scripts/ui/original_ui/source_main_menu_tiles.gd") as Script).new()
		if tiles.configure(_pack).get("ok",false):_menu_tiles=tiles
	if _menu_tiles==null:return _fail("source_menu_tiles_pack_scope_unavailable")
	if section!="character":return _menu_tiles.tile(section)
	var hud: Node=_hud.get_ref() if _hud!=null else null
	var state: Variant=hud.get("character_state") if hud!=null else null
	return _menu_tiles.tile(section,int(state.get("stat_points",0)) if state is Dictionary else 0)

## The original MainMenu_DominationStone tile. It is one of the menu tiles: the
## window's script (130 ms on a PC) is read when the window is opened.
func domination_menu_tile() -> Dictionary:
	return menu_tile("domination_stone")

func bind_world_map(image_adapter: RefCounted, context_provider: Callable, input_handler: Callable) -> Dictionary:
	var hud: Node=_hud.get_ref() if _hud!=null else null
	if hud==null or not is_instance_valid(_coordinates):return _fail("source_main_not_configured")
	var candidate=WorldMap.new()
	var configured: Dictionary=candidate.configure(_pack,hud,_coordinates,image_adapter,context_provider,input_handler)
	if not configured.get("ok",false):
		candidate.free()
		return configured
	if is_instance_valid(_world_map):
		_world_map.close()
		_world_map.queue_free()
	_world_map=candidate
	add_child(candidate)
	candidate.world_image_clicked.connect(func(payload: Dictionary) -> void: world_image_clicked.emit(payload))
	return configured

func has_world_map_binding() -> bool:
	return is_instance_valid(_world_map)

## True while an original window covers the field; overlays drawn above
## the HUD (developer tools) hide meanwhile.
func any_window_open() -> bool:
	return character_is_open() or npc_dialogue_is_open() or shop_window_is_open() or change_window_is_open() \
		or quest_window_is_open() or inventory_is_open() or domination_window_is_open() or world_map_is_open() or refine_window_is_open() or enchant_window_is_open() or clan_window_is_open() or storage_window_is_open() or store_window_is_open() or dungeon_window_is_open() or production_window_is_open() or teleport_window_is_open() or stat_detail_window_is_open() or death_window_is_open() or skill_window_is_open() or feature_window_is_open()

## The open original window's name for the performance report ("" = none); a
## window opened over another is named first.
func open_window_name() -> String:
	for name: String in _feature_windows:
		if _feature_windows[name].is_open():return name
	for name: String in ["enchant","refine","production","store","shop","storage","domination","skill","change","dungeon","teleport","clan","quest","stat_detail","death"]:
		if call(name+"_window_is_open"):return name
	if npc_dialogue_is_open():return "npc_dialogue"
	if world_map_is_open():return "world_map"
	if character_is_open():return "character"
	return "inventory" if inventory_is_open() else ""

func world_map_is_open() -> bool:
	return is_instance_valid(_world_map) and _world_map.is_open()

func toggle_world_map() -> Dictionary:
	if not is_instance_valid(_world_map):return _fail("source_world_map_not_configured")
	if _teleport_over_world_map:return close_world_map()
	_cancel_native_buttons()
	return _world_map.toggle()

func close_world_map() -> Dictionary:
	if not is_instance_valid(_world_map):return {"ok":true,"closed":true}
	if _teleport_over_world_map:
		_teleport_over_world_map=false
		close_teleport_window()
	var result: Dictionary=_world_map.close()
	_release_menu_page_leases()
	return result

func update_map_name(map_name: String) -> Dictionary:
	if not is_instance_valid(_coordinates):return _fail("source_main_not_configured")
	if is_instance_valid(_map_name_scene):
		_map_name_result=_map_bindings.refresh_name(_map_name_scene,map_name)
		return _map_name_result.duplicate(true)
	if _map_name_mount_attempted:return _map_name_result.duplicate(true)
	if not _pack.manifest.get("scenes",{}).has(MainMap.MINIMAP_MEMBER):return {"ok":true,"source_map_name_presented":false}
	_map_name_mount_attempted=true
	_map_bindings=MainMap.new()
	var hud: Node=_hud.get_ref() if _hud!=null else null
	var configured: Dictionary=_map_bindings.configure(_pack,hud)
	if not configured.get("ok",false):
		_map_name_result=configured
		return configured
	var name_contract: Dictionary=_map_bindings.build_name(map_name)
	_map_name_result=_mount_main_project(MainMap.MINIMAP_PROJECT,name_contract)
	if not _map_name_result.get("ok",false) and bool(name_contract.get("change_card_connected",false)):
		# The 카드 교체 side button must never cost the map name.
		var with_card: Dictionary=_map_name_result.duplicate(true)
		name_contract=_map_bindings.build_name(map_name,true,false)
		_map_name_result=_mount_main_project(MainMap.MINIMAP_PROJECT,name_contract)
		_map_name_result["optional_change_card_result"]=with_card
	if not _map_name_result.get("ok",false) and name_contract.get("source_node_offsets",[]).has(MainMap.ZONE_TEXT):
		# Optional source zone text must not remove the existing complete
		# owner map-name string when its source font/scope is unavailable.
		var with_zone: Dictionary=_map_name_result.duplicate(true)
		_map_name_result=_mount_main_project(MainMap.MINIMAP_PROJECT,_map_bindings.build_name(map_name,false,false))
		_map_name_result["optional_safe_label_result"]=with_zone
	if _map_name_result.get("ok",false):
		_map_name_scene=_map_name_result.scene
		_map_name_result.erase("scene")
	# The shortcut is optional. Its private textures can fail independently
	# of the map name, zone text and card shortcut mounted above.
	_mount_main_project(MainMap.MINIMAP_PROJECT,_map_bindings.build_memory_button())
	sync_legacy_visibility()
	if _orim_run:_apply_orim_run()
	return _map_name_result.duplicate(true)

func update_player(level: int, hp: int, max_hp: int, mp: int, max_mp: int, experience_value: int, exp_need: int, gold: int) -> Dictionary:
	apply_player_values(level,hp,max_hp,mp,max_mp,experience_value,exp_need,gold)
	if not is_instance_valid(_coordinates):return _fail("source_main_not_configured")
	return {"ok":last_result.get("ok",false),"components":{"exp":last_result.duplicate(true),"hp_mp":_char_result.duplicate(true),"combat":_combat_result.duplicate(true),"menu":_menu_result.duplicate(true),"wallet":_wallet_result.duplicate(true),"blessing":_blessing_result.duplicate(true),"map_name":_map_name_result.duplicate(true),"selected_target_name":_target_result.duplicate(true),"primary_stats":_primary_stats_result.duplicate(true),"joystick":_joystick_result.duplicate(true)},"complete_screen_contract":false,"game_state_written":false}

func apply_player_values(level: int, hp: int, max_hp: int, mp: int, max_mp: int, experience_value: int, exp_need: int, gold: int) -> void:
	var first: bool=not _has_player_values
	var exp_changed: bool=first or _exp_value!=experience_value or _exp_need!=exp_need
	var gold_changed: bool=first or _gold!=gold
	var changed: int=0
	if first or _char_values.hp!=hp or _char_values.max_hp!=max_hp:changed|=Vitals.CharField.HP
	if first or _char_values.mp!=mp or _char_values.max_mp!=max_mp:changed|=Vitals.CharField.MP
	if first or _char_values.level!=level:changed|=Vitals.CharField.LEVEL
	if changed!=0:_char_values={"hp":hp,"max_hp":max_hp,"mp":mp,"max_mp":max_mp,"level":level}
	_exp_value=experience_value
	_exp_need=exp_need
	_gold=gold
	_has_player_values=true
	if not is_instance_valid(_coordinates):return
	if not is_instance_valid(_exp_scene):
		if not _exp_mount_attempted or last_result.get("ok",false):_mount_exp()
	elif exp_changed:last_result=Vitals.refresh_exp(_exp_scene,_exp_value,_exp_need)
	if is_instance_valid(_char_scene):
		# The gauges show the 오림 hero while his run is on; the character's own
		# values are kept above and written back at its end.
		if changed!=0 and not _orim_run:_char_result=Vitals.refresh_char_info(_char_scene,_char_values,changed,_char_result.get("values",{}))
	elif not _char_mount_attempted and _pack.manifest.get("scenes",{}).has(Vitals.CHAR_MEMBER):
		_mount_char_info()
		_sync_chrome("char")
		if _orim_run:
			_orim_vitals={}
			_apply_orim_run()
	if not _core_attempted:_mount_core_controls()
	# Subsequent attack/defence changes are published by set_character_state.
	if first:refresh_primary_stats()
	if gold_changed:_refresh_wallet(true)

## Hud_CharInfo's alignment icon and number, read with every full publish and
## with the AI users' once-a-second name refresh (a purple name runs out);
## nothing is written while both are unchanged.
func refresh_alignment() -> void:
	var hud: Node=_hud.get_ref() if _hud!=null else null
	var world: Node=hud.get_parent() if hud!=null else null
	var users: Variant=world.get("ai_users") if world!=null else null
	if not is_instance_valid(_char_scene) or not users is Object or not users.get("state") is Object:return
	var value: int=users.state.alignment("player")
	var purple: bool=users.state.is_purple("player")
	if _alignment==null:
		_alignment=Alignment.new()
		_alignment.mount(_coordinates,_pack,HEADER,HEADER_PROJECT)
		_alignment.show_value(value,purple)
		# Without the records the HUD stays as it was; said once.
		if not _alignment.problem.is_empty():print("ALIGNMENT_HUD not shown: ",_alignment.problem)
		return
	_alignment.show_value(value,purple)

func refresh_primary_stats() -> Dictionary:
	refresh_alignment()
	var owned_before: bool=_chrome_owned("stats")
	var result: Dictionary=_refresh_primary_stats()
	if _chrome_owned("stats")!=owned_before:_sync_chrome("stats")
	if _combat!=null:_combat.show_attack_picture(_combat_scene,bool(_primary_stats_model.get("ranged",false)))
	return result.duplicate(true)

func _refresh_primary_stats() -> Dictionary:
	var hud: Node=_hud.get_ref() if _hud!=null else null
	if hud==null:return _fail("source_primary_stats_host_unavailable")
	var model: Dictionary=PrimaryStats.snapshot(hud)
	if not model.get("ok",false):
		if is_instance_valid(_primary_stats_scene):_primary_stats_scene.hide()
		_primary_stats_result=model
		return model
	if is_instance_valid(_primary_stats_scene):
		var previous: Dictionary=_primary_stats_model if _primary_stats_result.get("ok",false) else {}
		if model==previous:return _primary_stats_result
		_primary_stats_result=PrimaryStats.refresh(_primary_stats_scene,model,previous)
		if _primary_stats_result.get("ok",false):_primary_stats_model=model
		_primary_stats_scene.visible=_primary_stats_result.get("ok",false)
		return _primary_stats_result
	if _primary_stats_attempted:return _primary_stats_result
	_primary_stats_attempted=true
	var contract: Dictionary=PrimaryStats.build(_pack,hud)
	if not contract.get("ok",false):
		_primary_stats_result=contract
		return contract
	if _pack.layout_source(HEADER).get("_source_sha256")!=HEADER_SHA:
		_primary_stats_result=_fail("source_main_header_parent_identity_mismatch")
		return _primary_stats_result
	var scene:=Scene.new()
	_primary_stats_result=scene.configure_project(_pack,HEADER,HEADER_PROJECT,contract.bindings,contract.source_node_offsets)
	if not _primary_stats_result.get("ok",false):scene.free();return _primary_stats_result
	var icon: Dictionary=PrimaryStats.set_attack_icon(scene,model.ranged)
	if not icon.get("ok",false):
		scene.free()
		_primary_stats_result=icon
		return icon
	_coordinates.add_child(scene)
	_primary_stats_scene=scene
	_primary_stats_model=model
	_primary_stats_result["read_only"]=true
	_primary_stats_result["unconnected_controls"]=contract.get("unconnected_controls",[])
	return _primary_stats_result

func update_currency_balances(balances: Dictionary) -> Dictionary:
	var changed: bool=_balances.get("다이아")!=balances.get("다이아")
	if changed:
		_balances={"다이아":balances["다이아"]} if balances.has("다이아") else {}
		_refresh_wallet(false,true)
	return _wallet_result.duplicate(true)

func _refresh_wallet(gold_changed: bool, diamonds_changed: bool=false) -> void:
	if not _has_player_values or not _balances.has("다이아") or not is_instance_valid(_coordinates):return
	if not _pack.manifest.get("scenes",{}).has(Wallet.MEMBER):return
	if is_instance_valid(_wallet_scene):
		var retry: bool=not _wallet_result.get("ok",false)
		_wallet_result=Wallet.refresh(_wallet_scene,_gold,_balances,gold_changed or retry,diamonds_changed or retry)
		return
	if _wallet_mount_attempted:return
	_wallet_mount_attempted=true
	var header: Dictionary=_pack.layout_source(HEADER)
	if header.get("_source_sha256")!=HEADER_SHA:
		_wallet_result=_fail("source_main_header_parent_identity_mismatch")
		return
	var contract: Dictionary=Wallet.build(_pack,_gold,_balances,Callable(self,"_wallet_info") if FEATURE_WINDOW_PATHS.has("currency_info") and _pack.manifest.get("scenes",{}).has(Wallet.CURRENCY_INFO_MEMBER) else Callable())
	if not contract.get("ok",false):
		_wallet_result=contract
		return
	var scene=Scene.new()
	var configured: Dictionary=scene.configure_project(_pack,HEADER,1540,contract.bindings,contract.source_node_offsets)
	if not configured.get("ok",false):
		scene.free()
		_wallet_result=configured
		return
	_coordinates.add_child(scene)
	_wallet_scene=scene
	scene.visible=not _orim_run
	_wallet_result={"ok":true,"source":Wallet.MEMBER,"source_parent":HEADER,"source_project":1540,"partial_source_scene":true,"complete_screen_contract":false,"game_state_written":false}
	_sync_chrome("wallet")

## The wallet's Btn_Info: the original 재화 정보 window (Gem_All).
func _wallet_info() -> Dictionary:
	var hud: Node=_hud.get_ref() if _hud!=null else null
	if hud!=null and hud.has_method("open_currency_info"):hud.call("open_currency_info")
	return {"ok":true}

## Hud_AutoSlot (the HP potion slot) beside the wallet, over the HUD's own slot.
func refresh_potion_slot() -> void:
	var hud: Node=_hud.get_ref() if _hud!=null else null
	if hud==null or not is_instance_valid(_coordinates) or not hud.get("v20_potion_count") is Label:return
	if _potion_slot==null:
		_potion_slot=preload("res://scripts/ui/original_ui/source_main_potion_slot.gd").new()
		var header: Dictionary=_pack.layout_source(HEADER)
		var place: Dictionary=Scene._node_at_offset(header.get("nodeTree",{}),1540) if header.get("_source_sha256")==HEADER_SHA else {}
		if place.is_empty():return
		var at: Array=place.options.nodeOptions.position
		if _potion_slot.mount(_pack,_coordinates,hud,Vector2(at[0],at[1])):_sync_chrome("potion")
	_potion_slot.refresh(hud.v20_potion_count.text,int(hud.get("_v20_potion_icon_shown")))

func _refresh_blessing(hud: Node) -> void:
	var state: Dictionary=Blessing.source_state(hud)
	if not state.get("ok",false):
		if is_instance_valid(_blessing_scene):
			_blessing_scene.hide()
			_blessing_scene.queue_free()
			_blessing_mount_attempted=false
		_blessing_scene=null
		_blessing_model.clear()
		_blessing_result=state
		sync_legacy_visibility()
		return
	if is_instance_valid(_blessing_scene):
		if state==_blessing_model:return
		var result: Dictionary=Blessing.refresh(_blessing_scene,state,_blessing_info_in_scope,_blessing_icons,_blessing_model.get("stage",-1))
		result["icon_stage_connected"]=_blessing_icons.has(state.stage)
		_blessing_result=result
		if result.get("ok",false):_blessing_model=state;return
		_blessing_scene.hide();_blessing_scene.queue_free();_blessing_scene=null
		sync_legacy_visibility()
		return
	if _blessing_mount_attempted:return
	_blessing_mount_attempted=true
	var contract: Dictionary=Blessing.build(_pack,hud)
	if not contract.get("ok",false):_blessing_result=contract;return
	if _pack.layout_source(HEADER).get("_source_sha256")!=HEADER_SHA:_blessing_result=_fail("source_blessing_original_header_required");return
	var scene:=Scene.new()
	var scope: Array[int]=[]
	scope.assign(contract.source_node_offsets)
	var result: Dictionary=scene.configure_project(_pack,HEADER,1540,contract.bindings,scope)
	if not result.get("ok",false) and not contract.icons.is_empty():
		# Keep count and input even on a pack with incomplete art.
		scene.free()
		scene=Scene.new()
		contract=Blessing.build(_pack,hud,false)
		result=scene.configure_project(_pack,HEADER,1540,contract.bindings,scope)
	if not result.get("ok",false):scene.free();_blessing_result=result;return
	_blessing_icons=contract.icons
	_coordinates.add_child(scene)
	_blessing_scene=scene
	_blessing_model=state
	_blessing_info_in_scope=contract.info_in_scope
	scene.visible=not _orim_run
	_blessing_result={"ok":true,"amount_connected":true,"information_entry_connected":true,"rate_fields_connected":_blessing_info_in_scope,"source_parent":HEADER,"source_project":1540,"partial_source_scene":true,"complete_screen_contract":false,"icon_stage_connected":_blessing_icons.has(state.stage),"game_state_written":false}
	sync_legacy_visibility()

func _capture_existing_controls(hud: Node) -> void:
	var previous: Variant=hud.get("original_main_ui_controller")
	var blessing_visibility: Array=previous.source_blessing_control_availability() if is_instance_valid(previous) and previous.has_method("source_blessing_control_availability") else []
	for index: int in range(2):
		var control: Variant=hud.get(["v20_leaf_button","v20_leaf_count"][index])
		if control is CanvasItem and is_instance_valid(control):_legacy_blessing.append({"control":weakref(control),"visible":bool(blessing_visibility[index]) if index<blessing_visibility.size() else control.visible})
	var previous_quickslots: Array=previous.source_quickslot_availability() if is_instance_valid(previous) and previous.has_method("source_quickslot_availability") else []
	var buttons: Variant=hud.get("v20_quickslot_buttons")
	if buttons is Array:
		for index: int in range(buttons.size()):
			var button: Variant=buttons[index]
			if button is CanvasItem and is_instance_valid(button):_legacy_quickslots.append({"control":weakref(button),"visible":bool(previous_quickslots[index]) if index<previous_quickslots.size() else button.visible})
	if is_instance_valid(previous) and previous.has_method("source_control_availability"):
		_combat_availability=previous.source_control_availability()
	var controls: Dictionary={
		"attack":hud.get_node_or_null("Root/RightControls/AttackButton"),
		"auto":hud.get("v20_auto_button"),
		"target":hud.get_node_or_null("Root/V20GameplayHUD/SelectTarget"),
		"self":hud.get("v20_self_button")
	}
	var pickup: Variant=hud.get_parent().get("loot_pickup")
	if is_instance_valid(pickup):controls["pickup"]=pickup.get("pickup_button")
	for kind: String in controls:
		var control: Variant=controls[kind]
		if control is CanvasItem and is_instance_valid(control):_legacy_combat[kind]=weakref(control)
		if not _combat_availability.has(kind):_combat_availability[kind]=control is CanvasItem and is_instance_valid(control) and control.visible
	for kind: String in ["inventory","skills","shop","menu"]:
		var control: Node=hud.get_node("Root").find_child("Shortcut_"+kind,true,false)
		if control is CanvasItem:_legacy_shortcuts[kind]=weakref(control)
	_capture_legacy_chrome(hud,previous)

func source_control_availability() -> Dictionary:
	return _combat_availability.duplicate(true)

func _mount_core_controls() -> void:
	_core_attempted=true
	var hud: Node=_hud.get_ref() if _hud!=null else null
	if hud==null:return
	refresh_potion_slot()
	_mount_power_saving(hud)
	var world: Node=hud.get_parent()
	if _pack.manifest.get("scenes",{}).has(Combat.PAD):
		_combat=Combat.new()
		var configured: Dictionary=_combat.configure(_pack,hud,world)
		if configured.get("ok",false):
			var contract: Dictionary=_combat.build_core(_combat_availability)
			_combat_result=_mount_main_project(19912,contract)
			if _combat_result.get("ok",false):
				_combat_scene=_combat_result.scene
				_combat_owns_pickup=_combat_scene.get("source_nodes").has(Combat.PICKUP_BUTTON)
				_combat.refresh_presented(_combat_scene)
				_combat.show_attack_picture(_combat_scene,bool(_primary_stats_model.get("ranged",false)))
				_combat_result.erase("scene")
		else:
			_combat_result=configured
			if configured.get("code")=="source_main_combat_state_unavailable":_core_attempted=false
	if _pack.manifest.get("scenes",{}).has(MainMenu.MEMBER) and not is_instance_valid(_menu_scene):
		_menu=MainMenu.new()
		var configured: Dictionary=_menu.configure(_pack,hud)
		if configured.get("ok",false):
			_menu_result=_mount_main_project(MainMenu.MAIN_PROJECT,_menu.build_core())
			if _menu_result.get("ok",false):
				_menu_scene=_menu_result.scene
				_menu_result.erase("scene")
				_refresh_menu_weight()
				var bag: Variant=hud.get("lineage_inventory_ui")
				if is_instance_valid(bag) and bag.has_signal("weight_display_changed") and not bag.is_connected("weight_display_changed",_refresh_menu_weight):
					bag.connect("weight_display_changed",_refresh_menu_weight)
				_mount_death_alarm(hud)
		else:_menu_result=configured
	sync_legacy_visibility()
	if _orim_run:_apply_orim_run()

func _mount_main_project(offset: int, contract: Dictionary) -> Dictionary:
	if not contract.get("ok",false):return contract
	var scene=Scene.new()
	var scope: Array[int]=[]
	scope.assign(contract.source_node_offsets)
	var configured: Dictionary=scene.configure_project(_pack,MAIN,offset,contract.bindings,scope)
	if not configured.get("ok",false):
		scene.free()
		return configured
	_coordinates.add_child(scene)
	return {"ok":true,"scene":scene,"source":contract.member,"selected_source_offsets":contract.source_node_offsets.duplicate(),"partial_source_scene":true,"complete_screen_contract":false}

## 절전 모드 (power_saving_mode.gd): its button on the field and its screen.
const PowerSaving=preload("res://scripts/ui/original_ui/power_saving_mode.gd")
var _power_saving: Node

func _mount_power_saving(hud: Node) -> void:
	if is_instance_valid(_power_saving):return
	_power_saving=PowerSaving.create(_pack,hud,_coordinates)
	add_child(_power_saving)

func power_saving() -> Node:
	return _power_saving if is_instance_valid(_power_saving) else null

func refresh_combat() -> Dictionary:
	_refresh_auto_message()
	if _combat==null or not is_instance_valid(_combat_scene):return {"ok":true,"source_combat_presented":false}
	var result: Dictionary=_combat.refresh_presented(_combat_scene)
	result["auto_message"]=_auto_message_result.duplicate(true)
	return result

func _refresh_auto_message() -> Dictionary:
	if not _pack.manifest.get("scenes",{}).has(AutoMessage.MEMBER):return {"ok":true,"source_auto_message_in_pack":false}
	var hud: Node=_hud.get_ref() if _hud!=null else null
	if hud==null:return _fail("source_auto_message_host_unavailable")
	if _auto_message==null:
		var candidate=AutoMessage.new()
		_auto_message_result=candidate.configure(_pack,hud)
		if not _auto_message_result.get("ok",false):return _auto_message_result
		_auto_message=candidate
	var model: Dictionary=_auto_message.snapshot()
	if not model.get("ok",false):
		if is_instance_valid(_auto_message_scene):_auto_message_scene.hide()
		_auto_message_result=model
		return model
	if is_instance_valid(_auto_message_scene):
		if model!=_auto_message_model or not _auto_message_result.get("ok",false):_auto_message_result=_auto_message.refresh(_auto_message_scene)
		_auto_message_scene.visible=_auto_message_result.get("ok",false)
		_auto_message_model=model
		return _auto_message_result.duplicate(true)
	_auto_message_result=_mount_main_project(AutoMessage.MAIN_PROJECT,_auto_message.build())
	if _auto_message_result.get("ok",false):
		_auto_message_scene=_auto_message_result.scene
		_auto_message_result.erase("scene")
		_auto_message_model=model
	return _auto_message_result.duplicate(true)

func _refresh_menu_weight() -> void:
	if _menu!=null and is_instance_valid(_menu_scene):_menu.refresh_presented(_menu_scene)

func refresh_menu_state() -> Dictionary:
	if _menu==null or not is_instance_valid(_menu_scene):return {"ok":true,"source_menu_presented":false}
	if _death_alarm!=null:_death_alarm.refresh()
	return _menu.refresh_presented(_menu_scene)

## 복구 알림 (Hud_DeathPenalty) beside the top menu.
var _death_alarm: RefCounted
var death_alarm_result: Dictionary={}
func _mount_death_alarm(hud: Node) -> void:
	var alarm=DeathAlarm.new()
	death_alarm_result=alarm.configure(_pack,hud)
	if not death_alarm_result.get("ok",false):return
	death_alarm_result=alarm.mount(_menu_scene)
	if not death_alarm_result.get("ok",false):return
	_death_alarm=alarm
	alarm.refresh()

func death_alarm() -> RefCounted:
	return _death_alarm

## 켄트 성 공성전 on the HUD (source_main_siege_hud), made for the first siege.
var _siege_hud: RefCounted
func siege_hud() -> RefCounted:
	return _siege_hud

## True while the original siege time bar is on the screen.
func refresh_siege(now: Dictionary,room: bool) -> bool:
	if _siege_hud==null:
		if now.is_empty() or _pack==null or _hud==null:return false
		_siege_hud=preload("res://scripts/ui/original_ui/source_main_siege_hud.gd").new(_pack,_hud.get_ref())
	var alarm: bool=_death_alarm!=null and _death_alarm.last_state.get("shown",false)
	return _siege_hud.refresh(now,_menu_scene if is_instance_valid(_menu_scene) else null,_coordinates if is_instance_valid(_coordinates) else null,room,alarm)

func show_siege_end(words: String) -> bool:
	return _siege_hud!=null and _siege_hud.show_end(words,_coordinates if is_instance_valid(_coordinates) else null)

func refresh_inventory_notice() -> void:
	if _menu!=null:_menu.refresh_inventory_notice(_menu_scene)

func _mount_exp() -> Dictionary:
	if not _has_player_values:return _fail("source_main_player_values_pending")
	_exp_mount_attempted=true
	var contract: Dictionary=Vitals.build_exp(_pack,_exp_value,_exp_need)
	if not contract.get("ok",false):return _remember(contract)
	var scene=Scene.new()
	var configured: Dictionary=scene.configure_project(_pack,MAIN,EXP_PROJECT,contract.bindings)
	if not configured.get("ok",false):
		scene.free()
		return _remember(configured)
	_coordinates.add_child(scene)
	_exp_scene=scene
	_set_legacy_exp_visible(false)
	return _remember({"ok":true,"source":contract.member,"source_parent":MAIN,"source_project":EXP_PROJECT,"game_state_written":false,"complete_screen_contract":false})

func _mount_char_info() -> Dictionary:
	_char_mount_attempted=true
	var header: Dictionary=_pack.layout_source(HEADER) if _pack.has_method("layout_source") else {}
	if header.get("_source_sha256")!=HEADER_SHA:
		_char_result=_fail("source_main_header_parent_identity_mismatch")
		return _char_result
	var size_value: Variant=header.get("nodeTree",{}).get("options",{}).get("size")
	if not size_value is Array or size_value.size()!=2 or Vector2(float(size_value[0]),float(size_value[1]))!=_design_size:
		_char_result=_fail("source_main_header_coordinate_contract_mismatch")
		return _char_result
	var hud: Node=_hud.get_ref() if _hud!=null else null
	var contract: Dictionary=Vitals.build_char_info(_pack,hud,_char_values)
	if not contract.get("ok",false):
		_char_result=contract
		return contract
	var scene=Scene.new()
	var configured: Dictionary=scene.configure_project(_pack,HEADER,HEADER_PROJECT,contract.bindings,contract.source_node_offsets)
	if not configured.get("ok",false):
		scene.free()
		_char_result=configured
		return configured
	_coordinates.add_child(scene)
	_char_scene=scene
	_set_legacy_vitals_visible(false)
	_char_result={"ok":true,"source":contract.member,"source_parent":HEADER,"source_project":HEADER_PROJECT,"selected_source_offsets":contract.source_node_offsets.duplicate(),"values":contract.values,"partial_source_scene":true,"complete_screen_contract":false,"game_state_written":false}
	return _char_result

func _fit_source_coordinates() -> void:
	_cancel_native_buttons()
	var canvas: Control=_canvas.get_ref() if _canvas!=null else null
	if canvas==null or not is_instance_valid(_coordinates):return
	var factor: float=minf(canvas.size.x/_design_size.x,canvas.size.y/_design_size.y)
	if factor<=0:return
	# One outer viewport transform preserves the serialized component/node
	# positions. Centering letterboxes a different aspect ratio; no individual
	# source node is rearranged or assigned renewal layout coordinates.
	var padding: Vector2=(canvas.size-_design_size*factor)/2.0
	_coordinates.position=padding+Vector2(0,_design_size.y*factor)
	_coordinates.scale=Vector2(factor,factor)

func _set_legacy_exp_visible(value: bool) -> void:
	var hud: Object=_hud.get_ref() if _hud!=null else null
	if hud==null:return
	for field: String in ["exp_bar","exp_readout"]:
		var item: Variant=hud.get(field)
		if item is CanvasItem and is_instance_valid(item):item.visible=value

func _set_legacy_vitals_visible(value: bool) -> void:
	var hud: Object=_hud.get_ref() if _hud!=null else null
	if hud==null:return
	for field: String in ["hp_bar","mp_bar","v20_hp_text","v20_mp_text"]:
		var item: Variant=hud.get(field)
		if item is CanvasItem and is_instance_valid(item):item.visible=value

func sync_legacy_visibility() -> void:
	# Replacing a multi-component selection with a smaller one must restore
	# only the fields no longer owned by an accepted original component.
	_set_legacy_exp_visible(not is_instance_valid(_exp_scene))
	_set_legacy_vitals_visible(not is_instance_valid(_char_scene))
	for record: Dictionary in _legacy_blessing:
		var control: Object=record.control.get_ref()
		if control!=null:control.visible=false if is_instance_valid(_blessing_scene) else record.visible
	for record: Dictionary in _legacy_quickslots:
		var control: Object=record.control.get_ref()
		if control!=null:control.visible=false if _quickslot_view!=null and _quickslot_view.is_open() else record.visible
	var map_label: Object=_legacy_map_name.get_ref() if _legacy_map_name!=null else null
	if map_label!=null:map_label.visible=false if is_instance_valid(_map_name_scene) else _legacy_map_name_visible
	var message: Object=_legacy_message.get_ref() if _legacy_message!=null else null
	if message!=null:message.visible=_refine_outcome_scene()==null and _legacy_message_visible and not (is_instance_valid(_system_message_scene) and _system_message_result.get("ok",false))
	for kind: String in _legacy_combat:
		var control: Object=_legacy_combat[kind].get_ref()
		var owned: bool=is_instance_valid(_combat_scene) and (kind!="pickup" or _combat_owns_pickup)
		if control!=null:control.visible=false if owned else bool(_combat_availability.get(kind,false))
	for kind: String in _legacy_shortcuts:
		var control: Object=_legacy_shortcuts[kind].get_ref()
		if control!=null:control.visible=not is_instance_valid(_menu_scene)
	_sync_chrome()

func _sync_chrome(owner: String="") -> void:
	for record: Dictionary in _legacy_chrome:
		if owner.is_empty() or record.owner==owner:_apply_legacy_chrome(record,_chrome_owned(str(record.owner)))

func _remember(result: Dictionary) -> Dictionary:
	last_result=result.duplicate(true)
	return result

func _exit_tree() -> void:
	# The World is going: a result window only lets go of its guard and does
	# not have the HUD's card controls refreshed on the way out.
	for window: RefCounted in _feature_windows.values():
		if "on_closed" in window:window.on_closed=Callable()
	release(_restore_legacy)

func _notification(what: int) -> void:
	if not is_inside_tree() or _pack==null:return
	match what:
		NOTIFICATION_APPLICATION_PAUSED:
			if _pack.has_method("cancel_menu_warmup"):_pack.cancel_menu_warmup()
			if _inventory_view!=null:_inventory_view.invalidate_parked_cache()
			if _production_window!=null:_production_window.discard_parked()
			if _store_window!=null:_store_window.discard_lines()
			var guardian: RefCounted=feature_window("guardians")
			if guardian!=null:guardian.discard_parked_graph()
			discard_parked_symbol()

func release(restore_legacy: bool=true) -> void:
	_restore_legacy=restore_legacy
	show_orim_run(null,{})
	close_orim_result()
	if not restore_legacy: sync_full_menu_header(false)
	if _pack!=null and _pack.has_method("cancel_menu_warmup"):_pack.cancel_menu_warmup()
	discard_parked_symbol()
	if _production_window!=null:_production_window.discard_parked()
	if _store_window!=null:_store_window.discard_lines()
	set_process(false)
	_cancel_native_buttons()
	if is_inside_tree() and get_window().focus_exited.is_connected(_cancel_native_buttons):get_window().focus_exited.disconnect(_cancel_native_buttons)
	if is_instance_valid(_world_map):_world_map.close()
	close_character()
	close_npc_dialogue()
	if _dungeon_controls!=null:_dungeon_controls.close()
	if _workspace_controls!=null:_workspace_controls.close()
	close_enhance_action()
	close_quest_controls()
	close_quest_window()
	close_shop_window()
	close_change_window()
	close_feature_windows()
	if _inventory_lock_view!=null:_inventory_lock_view.close()
	close_inventory()
	if _inventory_view!=null:_inventory_view.invalidate_parked_cache()
	if _quickslot_view!=null:_quickslot_view.close()
	if _joystick_view!=null:
		_joystick_view.close(restore_legacy)
		if restore_legacy:_restore_log_position(_hud.get_ref() if _hud!=null else null)
	var canvas: Control=_canvas.get_ref() if _canvas!=null else null
	if canvas!=null and canvas.resized.is_connected(_fit_source_coordinates):canvas.resized.disconnect(_fit_source_coordinates)
	if is_instance_valid(_coordinates):
		_coordinates.visible=false
		_coordinates.process_mode=Node.PROCESS_MODE_DISABLED
		_coordinates.queue_free()
	_coordinates=null
	if restore_legacy:
		for record: Dictionary in _legacy_blessing:
			var control: Object=record.control.get_ref()
			if control!=null:control.visible=record.visible
		var message: Object=_legacy_message.get_ref() if _legacy_message!=null else null
		if message!=null:message.visible=_legacy_message_visible
		for record: Dictionary in _legacy_quickslots:
			var control: Object=record.control.get_ref()
			if control!=null:control.visible=record.visible
		var map_label: Object=_legacy_map_name.get_ref() if _legacy_map_name!=null else null
		if map_label!=null:map_label.visible=_legacy_map_name_visible
		_set_legacy_exp_visible(true)
		if is_instance_valid(_char_scene):_set_legacy_vitals_visible(true)
		for kind: String in _legacy_combat:
			var control: Object=_legacy_combat[kind].get_ref()
			if control!=null:control.visible=bool(_combat_availability.get(kind,false))
		for kind: String in _legacy_shortcuts:
			var control: Object=_legacy_shortcuts[kind].get_ref()
			if control!=null:control.visible=true
		for record: Dictionary in _legacy_chrome:_apply_legacy_chrome(record,false)

static func _fail(code: String) -> Dictionary:
	return {"ok":false,"code":code}

func _open_joystick(hud: Node) -> void:
	if not JoystickView.available(_pack):return
	var joystick: Variant=hud.get("joystick")
	if not joystick is Control or not is_instance_valid(joystick):
		_joystick_result=_fail("source_joystick_existing_control_required")
		return
	var candidate=JoystickView.new()
	_joystick_result=candidate.open(_pack,_coordinates,joystick)
	if not _joystick_result.get("handled",false):return
	_joystick_view=candidate
	# The original pad is wider than the TWILIGHT stick: start the existing
	# combat log right of it (its own layout keeps every other field).
	var combat_log: Variant=hud.get("log_label")
	var layer: Variant=hud.get("v20_layer")
	if not combat_log is Control or not layer is CanvasItem or not combat_log.has_meta("renewal_base_position") or not hud.has_method("_fit_hud"):return
	if not combat_log.has_meta(LOG_BASE_META):combat_log.set_meta(LOG_BASE_META,combat_log.get_meta("renewal_base_position"))
	var base: Vector2=combat_log.get_meta(LOG_BASE_META)
	var pad_right: float=(layer.get_global_transform().affine_inverse()*joystick.get_global_rect().end).x
	combat_log.set_meta("renewal_base_position",Vector2(maxf(base.x,ceilf(pad_right)+6.0),base.y))
	hud.call("_fit_hud")

func _restore_log_position(hud: Object) -> void:
	if not is_instance_valid(hud):return
	var combat_log: Variant=hud.get("log_label")
	if not combat_log is Control or not combat_log.has_meta(LOG_BASE_META):return
	combat_log.set_meta("renewal_base_position",combat_log.get_meta(LOG_BASE_META))
	combat_log.remove_meta(LOG_BASE_META)
	if hud.has_method("_fit_hud"):hud.call("_fit_hud")

func joystick_status() -> Dictionary:
	return _joystick_result.duplicate(true)

func source_chrome_availability() -> Dictionary:
	var values: Dictionary={}
	for record: Dictionary in _legacy_chrome:values[record.key]=record.value
	return values

func _capture_legacy_chrome(hud: Node, previous: Variant) -> void:
	# A replaced controller already hid these; take its recorded values.
	var prior: Dictionary=previous.source_chrome_availability() if is_instance_valid(previous) and previous.has_method("source_chrome_availability") else {}
	var layer: Variant=hud.get("v20_layer")
	var status: Node=layer.get_node_or_null("StatusPanel") if layer is Node else null
	var specs: Array=[
		# Hud_QuickSlot_All has no 사냥 / 기록 / 설정 button there: without a
		# picture they took touches unseen. The menu and Btn_Chat open them.
		["system_shortcuts",layer.get_node_or_null("SystemShortcuts") if layer is Node else null,"quickslots","visible"],
		# Hud_CharInfo shows the level in its class badge and opens the character
		# window from Btn_Status; the original HUD has no name or panel backdrop.
		["status_panel",status,"char","self_alpha"],
		["level_badge",hud.get("v20_level_badge"),"char","visible"],
		["status_name",hud.get("v20_status_name"),"char","visible"],
		["character_shortcut",status.find_child("CharacterShortcut",true,false) if status!=null else null,"char","visible"],
		# Hud_CharInfo Btn_Attack/Btn_Defense icons and values (primary stats).
		["stat_text",hud.get("v20_stat_text"),"stats","visible"],
		# Hud_PayLayout diamond/adena.
		["currency",hud.get("currency_readout"),"wallet","visible"],
		# Hud_AutoSlot: the potion's picture and count.
		["potion_button",hud.get("v20_potion_button"),"potion","visible"],
		["potion_count",hud.get("v20_potion_count"),"potion","visible"],
		# Hud_TopMenu store/bag/skill/quest/all. The world map stays reachable
		# from the original Btn_All menu (its 월드맵 tile).
		["main_shortcuts",layer.get_node_or_null("MainShortcuts") if layer is Node else null,"menu","visible"]
	]
	for spec: Array in specs:
		var control: Variant=spec[1]
		if not control is CanvasItem or not is_instance_valid(control):continue
		var property: String=spec[3]
		var value: Variant=prior.get(spec[0],control.visible if property=="visible" else control.self_modulate.a)
		_legacy_chrome.append({"key":spec[0],"control":weakref(control),"owner":spec[2],"property":property,"value":value})

func _chrome_owned(owner: String) -> bool:
	match owner:
		"quickslots":return _quickslot_view!=null and _quickslot_view.is_open()
		"char":return is_instance_valid(_char_scene)
		"stats":return is_instance_valid(_primary_stats_scene) and _primary_stats_scene.visible
		"wallet":return is_instance_valid(_wallet_scene)
		"menu":return is_instance_valid(_menu_scene)
		"potion":return _potion_slot!=null and _potion_slot.is_mounted()
	return false

static func _apply_legacy_chrome(record: Dictionary, owned: bool) -> void:
	var control: Object=record.control.get_ref()
	if control==null:return
	if record.property=="visible":control.visible=false if owned else bool(record.value)
	else:control.self_modulate.a=0.0 if owned else float(record.value)

# Reuse the generic 523 notice, not the dedicated collection, siege or
# defence announcements. TWILIGHT anchors its unchanged line at HUD centre.
const LOOT_NOTICE := "UI/CommonUi/Common_SystemMessage.csb"
var _loot_notice: Node2D

func hide_loot_notice() -> void:
	if is_instance_valid(_loot_notice): _loot_notice.hide()

func show_loot_notice(value: String, color: Color) -> bool:
	if not is_instance_valid(_coordinates) or _pack == null: return false
	if not is_instance_valid(_loot_notice):
		var scene := Scene.new()
		var bindings := {668:{"role":"consume","touch_enabled":false},
			180:{"role":"source_text","text":value}}
		var result := scene.configure_nodes(_pack, LOOT_NOTICE, [124,668,180], bindings)
		if not result.get("ok",false):
			scene.free()
			return false
		scene.position = _design_size * Vector2(0.5,-0.5) - scene.source_nodes[124].position
		scene.z_index = SYSTEM_MESSAGE_Z
		_coordinates.add_child(scene)
		_loot_notice = scene
	elif not _loot_notice.set_bound_text(180,value).get("ok",false):
		return false
	if not _loot_notice.set_bound_color(180,[color.r8,color.g8,color.b8]).get("ok",false): return false
	_loot_notice.show()
	return true
