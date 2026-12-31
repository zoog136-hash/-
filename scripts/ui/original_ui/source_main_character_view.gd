extends RefCounted
## The existing character tab caller opens the original six-value stats scope.
## Original parents, their opening clip and input nodes supply all geometry.
## source_main_hud.SLOT_ROUTED_META: a Common_Slot the router may press.
const SLOT_ROUTED_META="source_slot_routed"
const BLESS_FX=preload("res://scripts/ui/original_ui/source_item_bless_fx.gd")
const Scene=preload("res://scripts/ui/original_ui/sprite_scene.gd")
const Stats=preload("res://scripts/ui/original_ui/source_main_character_stats_bindings.gd")
const PARENT="UI/FloatingUiScene.csb"
const PARENT_SHA="b689e91a9fc15eda9c35bed5b1073588a33a416a57890c293c531fe5c69ccbc8"
const PROJECT=12856
const ALL="UI/FloatingUi/CharacterInfo_All.csb"
const ALL_SHA="d19edfa099c5770cf43f08bd73f9370185ac7dbccdb67b89bf39d77330527be7"
const STATS_PROJECT=1384
const CLOSE=2544
const DETAIL=4552
const DETAIL_TITLE=5020
## Btn_ElixirInfo (능력치 엘릭서): the original route to stat investment
## (Label_Guide: "스탯 / 능력치 투자 및 초기화를 진행하시려면 하단 아래 왼쪽
## 버튼을 터치해주세요"). Its Normal label and the Sp_New mark (Icn_Slot_New)
## shown while bonus stat points are unspent.
const STAT_POINTS=6208
const STAT_POINTS_NORMAL=7552
const STAT_POINTS_TITLE=7984
const STAT_POINTS_NEW=6264
## The rest of the original CharacterInfo_StatInfo page (user 2026-12-07
## "세부 UI까지 전부"): its frame (StatInfo_Base), each stat's plate (Img_Bg,
## Icn_Light), the LFE / DTH rows (their totals: original skills' lfe,
## combination DTH), the guide line and the stat tap: Btn_Normal shows its
## Btn_Pressed glow and the Nd_Stat_Detail card (title, value and the
## status sheet's lines for that stat, CharacterInfo_StatInfo_Detail_Text
## rows); the card's own full-size Btn_Close closes it. Nd_Etc counts the
## elixirs drunk (consumable_service.elixirs_used). Left out: Fx_Enchant.
const STAT_MEMBER="UI/FloatingUi/CharacterInfo_StatInfo.csb"
const STAT_BASE=45584
## [code, Btn_Normal, Btn_Pressed, Img_Bg, Icn_Light, Text_Title, Text_Title_Value]
const STAT_NODES: Array=[
	["STR",44656,43036,42656,42324,41968,41648],["DEX",40780,39244,38864,38532,38220,37900],
	["CON",37004,35468,35088,34756,34444,34124],["LFE",33256,31720,31340,31008,30696,30376],
	["INT",29508,27972,27592,27260,26948,26628],["WIS",25760,24224,23844,23512,23200,22880],
	["CHA",22020,20484,20104,19772,19460,19140],["DTH",18272,16736,16356,16024,15712,15392]]
const STAT_GUIDE=2308
const STAT_ETC=13956
const STAT_ELIXIR_TITLE=14784
const STAT_ELIXIR_VALUE=14412
const STAT_DETAIL=9404
const STAT_DETAIL_CLOSE=13124
const STAT_DETAIL_BG=12696
const STAT_DETAIL_TITLE=10288
const STAT_DETAIL_VALUE=9920
const STAT_DETAIL_LIST=9496
const STAT_DETAIL_LINE="UI/FloatingUi/CharacterInfo_StatInfo_Detail_Text.csb"
## Panel_Text, Text_Stat, Text_Value of the line member (its bookmark box
## and its 366 px rule stay out: the card's list is 180 px wide).
const LINE_PANEL=156
const LINE_LABEL=3456
const LINE_VALUE=3044
## The line's label sits at x 49 and its value at x 329 of a 354 px panel;
## in the card's 180 px list the label starts at 2 and the value at 128.
const LINE_LEFT: float=-47.0
const LINE_VALUE_SHIFT: float=-154.0
const LINE_STEP: float=30.0
var _stat_selected: int=-1
## The original 호칭 tab (Tab/Btn_NickName_On/Off) and its page
## (CharacterInfo_NickName): one Nd_List/Btn_Select row per title the
## character holds (world.titles: the 작위 title and the saved personal
## names; world.item_appellation523: the held possession title), each with
## its name, 사용 중 / 보유 and its first effect line (ListView_Buff's
## Panel_Buff). Tapping a row shows that title (작위: show / hide; a
## personal name: activate with its colour) through the existing title
## runtime (its save and HUD badge). 호칭 리스트 opens the original 작위
## window, 개인 호칭 the 523 personal page when available. Not connected:
## CharacterInfo_NickName_Detail (ranking / reset dates: no such data).
const NICK_TABS: Array[int]=[6192,4096]
const NICK_TAB_LABELS: Array[int]=[6592,4496]
const NICK_PROJECT=1120
const NICK_MEMBER="UI/FloatingUi/CharacterInfo_NickName.csb"
const NICK_LIST_BG=17052
const NICK_BTN_BG=16644
const NICK_DECO=10104
const NICK_MESSAGE=10448
const NICK_PAGES=16236
const NICK_DOTS: Array[int]=[5692,5356,4800,4468] # A on/off, B on/off
const NickRouter=preload("res://scripts/ui/original_ui/source_button_router.gd")
const NICK_ROW=10812
const NICK_ROW_GLOW: Array[int]=[14540,14136]
const NICK_NAME=12880
const NICK_INFO=12488
const NICK_BUFF_LIST=10888
const NICK_BUFF=10940
const NICK_BUFF_LABEL=11376
const NICK_BUFF_VALUE=10992
const NICK_LIST_BUTTON: Array[int]=[8324,8764,8376]
## Btn_Personal: button, Normal (Icn_Btn_Set_Off), its label, its icon and
## Checked (Icn_Btn_Set_On) with the same two, shown while one is applied.
const NICK_PERSONAL: Array[int]=[372,2600,2984,2656,1708,2092,1764]
const NICK_ROW_STEP: float=55.0
const NICK_ROWS_MAX: int=7
const PersonalPage=preload("res://scripts/ui/original_ui/source_personal_title_page.gd")
var personal_page: RefCounted
var _nick_rows: Array=[]
var _nick_personal_page: bool=false
var _nick_area: Control
var _nick_finger: int=-1
var _nick_delta:=Vector2.ZERO
const EQUIP_TABS: Array[int]=[16212,14056]
const STATS_TABS: Array[int]=[11168,9064]
const CHROME: Array[int]=[22036,21628,21192,20820,20424,19940,19600,19208,18868]
const Equipment=preload("res://scripts/ui/original_ui/source_main_character_equipment_bindings.gd")
const EQUIP_PROJECT=1648
const EQUIP_BG=22296
const EQUIP_PAGES=21220
## CharacterInfo_EquipInfo bottom bar: BtnBg and Menu_Button Btn_1Set/2Set/
## 3Set, each [button, Normal, Disabled, Checked, labels...]. The active
## 장비 SET shows Checked; the others Normal (world.switch_equipment_set).
const EQUIP_BTN_BG=21628
const EQUIP_SETS: Array=[[16200,18020,17136,16256,18416,17520,16640],[12728,14552,13668,12784,14936,14052,13168],[9356,11180,10296,9412,11564,10680,9796]]
## The Icon sprite under each Normal / Disabled / Checked state, per SET.
const EQUIP_SET_ICONS: Array=[[18076,17192,16312],[14608,13724,12840],[11236,10352,9468]]
## ListView_PageIcon and its CharacterInfo_EquipInfo_PageIcon (22 wide).
const EQUIP_DOTS=20376
const DOT_ON=584
const DOT_OFF=184
const DOT_WIDTH: float=22.0
var _dots: Array[Node2D]=[]
var _page_total: int=0
const PAGE_MEMBERS: Array[String]=["UI/FloatingUi/CharacterInfo_EquipSlotSet_A.csb","UI/FloatingUi/CharacterInfo_EquipSlotSet_B.csb"]
var _live_slots: Dictionary={}
var _live_set: int=-1
var _nick_inputs: Array=[]
var _equipment: RefCounted
## CharacterInfo_EquipSlotSet_D (변신/마법인형/성물), read and built on the
## first turn past the equipment pages.
const CARD_PAGE_SCRIPT="res://scripts/ui/original_ui/source_character_card_page.gd"
var _cards: RefCounted
var _page_view: Node2D
var _page_index: int=0
var _page_drag: float=0.0
var _page_finger: int=-1
var _page_start: Vector2
var _page_moved: bool=false
var _mode: String=""
var _parent: WeakRef
signal closed
signal return_to_equipment_requested
var _pack: RefCounted
var _hud: WeakRef
var _scene: Node2D
var _stats: Node2D
var _model: Dictionary={}
var _bounds: Control

func configure(pack: RefCounted, hud: Node, image_provider: Callable=Callable()) -> Dictionary:
	if pack==null or not is_instance_valid(hud):return _fail("source_character_existing_host_required")
	if pack.manifest.get("files",{}).get(PARENT,{}).get("sha256")!=PARENT_SHA or pack.manifest.get("files",{}).get(ALL,{}).get("sha256")!=ALL_SHA:return _fail("source_character_original_parent_identity_mismatch")
	_pack=pack
	_hud=weakref(hud)
	if image_provider.is_valid():
		var candidate=Equipment.new()
		if candidate.configure(pack,hud,image_provider).get("ok",false):_equipment=candidate
	return {"ok":true,"partial_source_scene":true,"complete_screen_contract":false,"equipment_page":_equipment!=null}

## The original equipment tab: CharacterInfo_All with its EquipInfo page and
## EquipSlotSet_A/B and the optional 523 C panel in the EquipInfo PageView.
## Each slot shows the TWILIGHT item equipped in its physical slot; tapping
## one runs the existing equipment button, which opens the bag's original
## item detail for that physical item (its 해 제 unequips).
func open_equipment(parent: Node) -> Dictionary:
	var hud: Object=_hud.get_ref() if _hud!=null else null
	if hud==null or not is_instance_valid(parent):return _fail("source_character_original_mount_unavailable")
	if _equipment==null:return _fail("source_character_original_equipment_unavailable")
	var side: Variant=hud.get("lineage_side_ui")
	if is_instance_valid(side) and side.has_method("sync_original_equipment_actions"):
		side.sync_original_equipment_actions(hud.get("character_state"))
	for member: String in PAGE_MEMBERS:
		if not _pack.manifest.get("scenes",{}).has(member):return _fail("source_character_original_equipment_page_missing")
	var contracts: Array[Dictionary]=[]
	for member: String in PAGE_MEMBERS:
		var contract: Dictionary=_equipment.build(member)
		if not contract.get("ok",false):return contract
		contracts.append(contract)
	var members: Array[String]=PAGE_MEMBERS.duplicate()
	var extra:=Equipment.EXTRA.new()
	if extra.select(_pack,OS.get_environment("TWILIGHT_SOURCE523_UI_ICONS")):
		var third: Dictionary=_equipment.build(Equipment.EXTRA.MEMBER,extra)
		if third.get("ok",false):contracts.append(third)
	close()
	var scope: Array[int]=CHROME.duplicate()
	scope.append(CLOSE)
	scope.append(EQUIP_PROJECT)
	var bindings: Dictionary={22036:{"role":"consume"},CLOSE:{"role":"button","activate":Callable(self,"_close_requested")},EQUIP_PROJECT:{"role":"project","visible":true,"source_node_offsets":[EQUIP_BG,EQUIP_PAGES],"bindings":{EQUIP_PAGES:{"role":"source_pages","input":Callable(self,"_page_input")}}}}
	var dot_source:=Equipment.EXTRA.new()
	if not dot_source.select(_pack,OS.get_environment("TWILIGHT_SOURCE523_UI_ICONS"),Equipment.EXTRA.PAGE_ICON):dot_source=null
	else:
		bindings[EQUIP_PROJECT].source_node_offsets.append(EQUIP_DOTS)
		bindings[EQUIP_PROJECT].bindings[EQUIP_DOTS]={"role":"source_list","row_offsets":[],"input":Callable(self,"_page_input")}
	_add_equipment_sets(bindings[EQUIP_PROJECT],hud)
	for pair: Array in [[EQUIP_TABS,[16612,14460]],[STATS_TABS,[11568,9464]]]:
		var is_equipment: bool=pair[0]==EQUIP_TABS
		for index: int in range(2):
			var offset: int=pair[0][index]
			scope.append(offset)
			scope.append(pair[1][index])
			bindings[offset]={"role":"button","visible":is_equipment if index==0 else not is_equipment,"activate":Callable(self,"_equipment_tab_requested") if is_equipment else Callable(self,"_stats_tab_requested")}
			bindings[pair[1][index]]={"role":"static_source_text"}
	_add_nick_tab(scope,bindings,false)
	var next:=Scene.new()
	var result: Dictionary=next.configure_nodes(_pack,PARENT,[PROJECT],{PROJECT:{"role":"project","source_node_offsets":scope,"bindings":bindings}})
	if not result.get("ok",false):next.free();return result
	var info: Dictionary=next.project_player([PROJECT,EQUIP_PROJECT])
	if not info.get("ok",false):next.free();return info
	var page_node: Variant=info.player.get("source_nodes").get(EQUIP_PAGES)
	var pages: Variant=(page_node.get_meta("source_pages") if page_node.has_meta("source_pages") else null) if is_instance_valid(page_node) else null
	if not is_instance_valid(pages):next.free();return _fail("source_character_original_page_view_unavailable")
	for index: int in range(contracts.size()):
		var contract: Dictionary=contracts[index]
		var page_scope: Array[int]=[]
		page_scope.assign(contract.source_node_offsets)
		page_scope.append(int(contract.panel_offset))
		# Empty physical slots can become occupied without replacing the
		# entrance scene. The original icon node stays hidden until verified.
		for row: Dictionary in contract.rows:
			if row.physical_slot=="":continue
			var binding: Dictionary=contract.bindings[row.source_project_offset]
			if not binding.bindings.has(Equipment.ICON):
				binding.source_node_offsets.append(Equipment.ICON)
				binding.bindings[Equipment.ICON]={"role":"source_asset_slot","visible":false}
		var page:=Scene.new()
		var optional: bool=contract.member==Equipment.EXTRA.MEMBER
		result=page.configure_nodes(extra if optional else _pack,contract.member,page_scope,contract.bindings)
		if result.get("ok",false):result=pages.register_original_page(page,int(contract.panel_offset),index)
		if not result.get("ok",false):
			page.free()
			if optional:continue
			next.free()
			return result
		if optional:
			members.append(contract.member)
			# B's authored hidden rune nodes overlap the bangle positions.
			# Keep the existing B fallback only when C cannot mount.
			for name: String in ["rune","rune2"]:_hide_slot(name)
		# No character slot is a PointerTransfer item (it owns bag, quick and
		# skill slots only), so every slot's own button goes to the original
		# button router. An empty slot runs empty_slot (open the bag / notice);
		# an equipped one runs activate -> the existing equipment button ->
		# the bag's item detail for that physical item (user 2026-12-08,
		# OTA 523.1316: a touch on an equipped item showed nothing, because
		# the router skips Common_Slot subtrees that are not marked routed).
		for row: Dictionary in contract.rows:
			var slot_player: Dictionary=page.project_player([int(row.source_project_offset)])
			if not slot_player.get("ok",false):next.free();return slot_player
			_route_slot(slot_player.player)
			if row.physical_slot!="":
				_live_slots[row.physical_slot]={"member":contract.member,"page":page,"slot":slot_player.player,
					"row":row,"locked":_slot_locked(hud.character_state,row.record)}
		for offset: Variant in contract.owner_results:
			var slot: Dictionary=page.project_player([int(offset)])
			if not slot.get("ok",false):next.free();return slot
			var uploaded: Dictionary=slot.player.set_bound_source_visual_result(Equipment.ICON,contract.owner_results[offset])
			# A picture that cannot be shown leaves only that slot empty.
			if not uploaded.get("ok",false):continue
			slot.player.set_bound_visible(Equipment.ICON,true)
			for row: Dictionary in contract.rows:
				if int(row.source_project_offset)!=int(offset):continue
				var icon: Variant=slot.player.get("source_nodes").get(Equipment.ICON)
				# Original Fx_Item_Bless glint on a blessed equipped item.
				if icon is Node2D:BLESS_FX.apply(icon,_glint_record(hud.get("character_state"),row.record))
	# Without C the runes stay on B, on top of the two normal bangles.
	if not members.has(Equipment.EXTRA.MEMBER):
		for name: String in ["bracelet","bracelet2"]:_hide_slot(name)
	_page_total=members.size()+(1 if members.has(Equipment.EXTRA.MEMBER) else 0)
	if _page_index==members.size() and _mount_card_page(pages):members.append(_cards.MEMBER)
	_page_index=clampi(_page_index,0,members.size()-1)
	pages.set_page_index(_page_index)
	_sync_glints(pages)
	var all: Dictionary=next.project_player([PROJECT])
	if not all.get("ok",false):next.free();return all
	var bounds: Control=_background_input(all.player)
	if bounds==null:next.free();return _fail("source_character_original_background_input_missing")
	result=next.play("CharacterInfo_All_On",false)
	if not result.get("ok",false):next.free();return result
	parent.add_child(next)
	next.z_index=150
	_scene=next
	_bounds=bounds
	_page_view=pages
	_dots=[]
	if dot_source!=null:_fill_page_dots(info.player,dot_source)
	_mode="equipment"
	_live_set=equipment_set_shown()
	_parent=weakref(parent)
	return {"ok":true,"handled":true,"member":ALL,"tab":"equipment","pages":members,"partial_source_scene":true,"complete_screen_contract":false,"game_state_written":false}

## The 장비 SET buttons join the EquipInfo project scope when the world owns
## the SETs; without it the authored bar stays undrawn as before.
func _add_equipment_sets(project: Dictionary, hud: Object) -> void:
	var world: Object=hud.get_parent() if hud is Node else null
	if world==null or not world.has_method("switch_equipment_set") or not world.has_method("equipment_set_active"):return
	var active: int=int(world.call("equipment_set_active"))
	project.source_node_offsets.append(EQUIP_BTN_BG)
	for index: int in EQUIP_SETS.size():
		var row: Array=EQUIP_SETS[index]
		project.source_node_offsets.append_array(row)
		project.source_node_offsets.append_array(EQUIP_SET_ICONS[index])
		project.bindings[int(row[0])]={"role":"button","title":"","displaystate":true,"activate":Callable(self,"_equipment_set_requested").bind(index)}
		project.bindings[int(row[1])]={"visible":index!=active}
		project.bindings[int(row[2])]={"visible":false}
		project.bindings[int(row[3])]={"visible":index==active}
		for label: int in row.slice(4):project.bindings[label]={"role":"static_source_text"}

func _hide_slot(physical_slot: String) -> void:
	var live: Dictionary=_live_slots[physical_slot]
	live.page.source_nodes[live.row.source_project_offset].visible=false

## ListView_PageIcon: one CharacterInfo_EquipInfo_PageIcon per page, centred
## (the list is as wide as seven of them), Sp_On on the shown page.
func _fill_page_dots(info: Node2D, source: RefCounted) -> void:
	var list: Variant=info.source_nodes.get(EQUIP_DOTS)
	var content: Variant=list.get_meta("source_list_content") if is_instance_valid(list) and list.has_meta("source_list_content") else null
	if not content is Node2D:return
	var width: float=float(list.get_meta("source_size",[DOT_WIDTH*7.0])[0])
	for index: int in _page_total:
		var dot:=Scene.new()
		if not dot.configure_nodes(source,source.PAGE_ICON.member,[DOT_ON,DOT_OFF],{DOT_ON:{"visible":index==_page_index},DOT_OFF:{"visible":index!=_page_index}}).get("ok",false):
			dot.free()
			return
		# Panel_PageIcon is anchored at its middle.
		dot.position=Vector2((width-DOT_WIDTH*float(_page_total))*0.5+DOT_WIDTH*(float(index)+0.5),-DOT_WIDTH*0.5)
		content.add_child(dot)
		_dots.append(dot)

func _sync_page_dots() -> void:
	for index: int in _dots.size():
		_dots[index].set_bound_visible(DOT_ON,index==_page_index)
		_dots[index].set_bound_visible(DOT_OFF,index!=_page_index)

func equipment_set_shown() -> int:
	var all: Dictionary=_scene.project_player([PROJECT,EQUIP_PROJECT]) if is_instance_valid(_scene) and _mode=="equipment" else {}
	if not all.get("ok",false):return -1
	for index: int in EQUIP_SETS.size():
		var checked: Variant=all.player.source_nodes.get(int(EQUIP_SETS[index][3]))
		if checked is CanvasItem and (checked as CanvasItem).visible:return index
	return -1

func _equipment_set_requested(index: int) -> Dictionary:
	var hud: Object=_hud.get_ref() if _hud!=null else null
	var world: Object=hud.get_parent() if hud is Node else null
	if world==null or not world.has_method("switch_equipment_set"):return _fail("source_character_equipment_sets_unavailable")
	var result: Dictionary=world.call("switch_equipment_set",index)
	# UITextData_Korean 54871 / 54881. The world's own line stays when a piece
	# of the set could not be worn: it says how many.
	if result.get("ok",false) and int(result.get("missing",0))==0 and hud.has_method("show_message"):
		hud.call("show_message","장비 세트 변경에 성공했습니다." if result.get("changed",false) else "현재 장비 세트와 동일한 상태입니다.")
	if result.get("changed",false) and is_open():refresh()
	return result

## Marks every node of an original Common_Slot as router-owned (as the NPC
## store's product slots): the router walks the slot down to its Btn.
static func _route_slot(node: Node) -> void:
	var identity: Variant=node.get_meta("original_ui_source",{})
	if identity is Dictionary and identity.get("scene")==Equipment.COMMON:node.set_meta(SLOT_ROUTED_META,true)
	for child: Node in node.get_children():_route_slot(child)

static func _background_input(all_player: Node) -> Control:
	var background: Variant=all_player.get("source_nodes").get(22036)
	if not is_instance_valid(background):return null
	var origin: Node=background.get_node_or_null("SourceContentOrigin")
	if origin==null:return null
	for node: Node in origin.get_children():
		if node is Control and node.mouse_filter==Control.MOUSE_FILTER_STOP:return node
	return null

## The HUD consumes touches inside CharacterInfo before PageView.gui_input.
## Observe that same finger on slots and empty space. Let ordinary taps reach
## the existing slot router. Once dragged, never release as an item tap.
func route_equipment_page(event: InputEvent, inside: bool) -> bool:
	if _mode!="equipment" or not is_instance_valid(_page_view):return false
	var area: Control=_page_view.input_control()
	if event is InputEventScreenTouch and event.pressed and not event.canceled:
		if _page_finger>=0 and event.index!=_page_finger:return true
		_page_finger=-1
		if inside and Rect2(Vector2.ZERO,area.size).has_point(area.get_global_transform_with_canvas().affine_inverse()*event.position):
			_page_start=event.position
			_page_finger=event.index
			_page_moved=_cards!=null and _cards.help_is_open()
		return _page_moved and _page_finger==event.index
	if _page_finger<0 or event.index!=_page_finger:return false
	var offset: Vector2=event.position-_page_start
	if offset.length()>NickRouter.DRAG_SLOP:_page_moved=true
	if event is InputEventScreenTouch:
		_page_finger=-1
		if _cards!=null and _cards.help_is_open():_cards.close_help()
		elif not event.canceled and absf(offset.x)>absf(offset.y):
			_turn_page(offset.x)
	return _page_moved

func _page_input(event: InputEvent) -> void:
	if not is_instance_valid(_page_view):return
	if (event is InputEventScreenTouch or (event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT)) and event.pressed:
		_page_drag=0.0
		return
	if event is InputEventScreenDrag or (event is InputEventMouseMotion and event.button_mask&MOUSE_BUTTON_MASK_LEFT):
		_page_drag+=event.relative.x
		_turn_page(_page_drag)

func _turn_page(distance: float) -> void:
	if absf(distance)<60.0:return
	var next_index: int=_page_index+(1 if distance<0.0 else -1)
	_page_drag=0.0
	if next_index==_page_view._pages.size():_mount_card_page(_page_view)
	if next_index>=0 and _page_view._pages.has(next_index) and _page_view.set_page_index(next_index).get("ok",false):
		_page_index=next_index
		_sync_page_dots()
		_sync_glints(_page_view)

## The card page follows the equipment pages; without its original record in
## the installed pack the window ends at the equipment pages.
func _mount_card_page(pages: Node2D) -> bool:
	if _cards!=null and is_instance_valid(_cards.page) and _cards.page.get_parent()==pages:return false
	if _cards==null:_cards=load(CARD_PAGE_SCRIPT).new()
	return _cards.mount(_pack,_hud.get_ref(),pages,pages._pages.size())

func _equipment_tab_requested() -> Dictionary:
	return {"ok":true,"handled":true}

func _stats_tab_requested() -> Dictionary:
	var hud: Object=_hud.get_ref() if _hud!=null else null
	var parent: Object=_parent.get_ref() if _parent!=null else null
	var side: Variant=hud.get("lineage_side_ui") if hud!=null else null
	if is_instance_valid(side) and side.has_method("_show_stats_page"):side.call("_show_stats_page")
	close()
	var opened: Dictionary=open_stats(parent) if parent!=null else _fail("source_character_original_mount_unavailable")
	# A stats page that cannot be built (no player values yet) goes through
	# the HUD caller, which holds the window while the original UI is expected.
	if not opened.get("handled",false) and hud!=null and hud.has_method("open_character"):hud.call("open_character")
	return opened

func open_stats(parent: Node) -> Dictionary:
	var hud: Object=_hud.get_ref() if _hud!=null else null
	if hud==null or not is_instance_valid(parent):return _fail("source_character_original_mount_unavailable")
	var side: Variant=hud.get("lineage_side_ui")
	var current_page: Variant=side.get("stats_page") if is_instance_valid(side) else null
	if not current_page is Control or not current_page.visible:return _fail("source_character_existing_stats_tab_selection_required")
	var owner_actions: Dictionary=_owner_actions_supported(hud)
	if not owner_actions.get("ok",false):return owner_actions
	var contract: Dictionary=Stats.build(_pack,hud)
	if not contract.get("ok",false):return contract
	if not hud.has_method("open_detailed_status"):return _fail("source_character_existing_detail_caller_required")
	contract.source_node_offsets.append(DETAIL)
	contract.source_node_offsets.append(DETAIL_TITLE)
	contract.bindings[DETAIL]={"role":"button","activate":Callable(self,"_detail_requested")}
	contract.bindings[DETAIL_TITLE]={"role":"static_source_text"}
	if hud.has_method("open_stat_distribution"):
		for offset: int in [STAT_POINTS,STAT_POINTS_NORMAL,STAT_POINTS_TITLE,STAT_POINTS_NEW]:contract.source_node_offsets.append(offset)
		contract.bindings[STAT_POINTS]={"role":"button","activate":Callable(self,"_stat_points_requested")}
		contract.bindings[STAT_POINTS_TITLE]={"role":"static_source_text"}
		contract.bindings[STAT_POINTS_NEW]={"visible":_unspent_points(hud)>0}
	if _pack.manifest.get("scenes",{}).has(STAT_DETAIL_LINE):_extend_stats_scope(contract,hud)
	if is_open() and _mode=="stats":return refresh()
	close()
	var scope: Array[int]=CHROME.duplicate()
	scope.append(CLOSE)
	scope.append(STATS_PROJECT)
	var bindings: Dictionary={22036:{"role":"consume"},CLOSE:{"role":"button","activate":Callable(self,"_close_requested")},STATS_PROJECT:{"role":"project","visible":true,"source_node_offsets":contract.source_node_offsets,"bindings":contract.bindings}}
	for pair: Array in [[EQUIP_TABS,[16612,14460]],[STATS_TABS,[11568,9464]]]:
		var is_stats: bool=pair[0]==STATS_TABS
		for index: int in range(2):
			var offset: int=pair[0][index]
			scope.append(offset)
			scope.append(pair[1][index])
			bindings[offset]={"role":"button","visible":is_stats if index==0 else not is_stats,"activate":Callable(self,"_stats_requested") if is_stats else Callable(self,"_equipment_requested")}
			bindings[pair[1][index]]={"role":"static_source_text"}
	_add_nick_tab(scope,bindings,false)
	var next:=Scene.new()
	var result: Dictionary=next.configure_nodes(_pack,PARENT,[PROJECT],{PROJECT:{"role":"project","source_node_offsets":scope,"bindings":bindings}})
	if not result.get("ok",false):next.free();return result
	var child: Dictionary=next.project_player([PROJECT,STATS_PROJECT])
	if not child.get("ok",false):next.free();return child
	var all: Dictionary=next.project_player([PROJECT])
	if not all.get("ok",false):next.free();return all
	var background: Variant=all.player.get("source_nodes").get(22036)
	var bounds: Control
	if is_instance_valid(background):
		var origin: Node=background.get_node_or_null("SourceContentOrigin")
		if origin!=null:
			for node: Node in origin.get_children():
				if node is Control and node.mouse_filter==Control.MOUSE_FILTER_STOP:bounds=node;break
	if bounds==null:next.free();return _fail("source_character_original_background_input_missing")
	# This is the actual source parent clip for CharacterInfo_All_Layout.
	# CharacterInfo_StatInfo_On belongs to another parent layout; it is not
	# selected merely because its name contains StatInfo.
	result=next.play("CharacterInfo_All_On",false)
	if not result.get("ok",false):next.free();return result
	parent.add_child(next)
	next.z_index=150
	_scene=next
	_stats=child.player
	_bounds=bounds
	_mode="stats"
	_parent=weakref(parent)
	_model=contract["values"].duplicate(true)
	return {"ok":true,"handled":true,"member":ALL,"tab":"stats","bound_fields":Stats.FIELDS.duplicate(),"partial_source_scene":true,"complete_screen_contract":false,"game_state_written":false,"unresolved_fields":["LFE_DTH_Elixir_detail_contracts","equipment class/mode to page selection and remaining slot aliases","nickname and other original character modes"]}

## Adds the page's frame, plates, LFE/DTH rows, guide and the stat card.
func _extend_stats_scope(contract: Dictionary, hud: Object) -> void:
	var tree: Dictionary=_pack.scene(STAT_MEMBER).get("nodeTree",{})
	var offsets: Array=contract.source_node_offsets
	var add: Callable=func(offset: int) -> void:
		if not offsets.has(offset):offsets.append(offset)
	for offset: int in _subtree(tree,STAT_BASE):add.call(offset)
	var extra: Dictionary=extra_stat_values(hud)
	for index: int in range(STAT_NODES.size()):
		var row: Array=STAT_NODES[index]
		for offset: int in [row[3],row[4]]:add.call(offset)
		# LFE / DTH text only with a value (the six are already Stats').
		if extra.has(row[0]) or not str(row[0]) in ["LFE","DTH"]:
			add.call(row[5])
			add.call(row[6])
		for offset: int in _subtree(tree,row[1]):add.call(offset)
		for offset: int in _subtree(tree,row[2]):add.call(offset)
		contract.bindings[row[1]]={"role":"button","activate":Callable(self,"_stat_tapped").bind(index)}
		contract.bindings[row[2]]={"role":"button","visible":false,"activate":Callable(self,"_stat_tapped").bind(index)}
		if extra.has(row[0]):
			contract.bindings[row[5]]={"role":"static_source_text"}
			contract.bindings[row[6]]={"role":"source_text","text":str(extra[row[0]])}
	var elixirs: String=elixir_count(hud)
	if not elixirs.is_empty():
		for offset: int in _subtree(tree,STAT_ETC):add.call(offset)
		contract.bindings[STAT_ELIXIR_TITLE]={"role":"static_source_text"}
		contract.bindings[STAT_ELIXIR_VALUE]={"role":"source_text","text":elixirs}
	add.call(STAT_GUIDE)
	contract.bindings[STAT_GUIDE]={"role":"static_source_text"}
	for offset: int in _subtree(tree,STAT_DETAIL):
		if offset!=STAT_DETAIL_BG:add.call(offset)
	contract.bindings[STAT_DETAIL]={"visible":false}
	# The card-sized transparent close button keeps Cocos Studio's default
	# "Button" caption (no font resource), drawn under the card's Img_Bg01.
	contract.bindings[STAT_DETAIL_CLOSE]={"role":"button","title":"","activate":Callable(self,"_stat_detail_closed")}
	contract.bindings[STAT_DETAIL_TITLE]={"role":"source_text","text":""}
	contract.bindings[STAT_DETAIL_VALUE]={"role":"source_text","text":""}
	contract.bindings[STAT_DETAIL_LIST]={"role":"source_list","row_offsets":[]}

## LFE (the original skills' life stat) and DTH (combination death stat);
## the six others come from character_state through Stats.
static func extra_stat_values(hud: Object) -> Dictionary:
	var result: Dictionary={}
	var state: Variant=hud.get("character_state") if is_instance_valid(hud) else null
	if state is Dictionary and typeof(state.get("combination_death_stat"))==TYPE_INT:result["DTH"]=int(state.combination_death_stat)
	var world: Variant=hud.get_parent() if hud is Node else null
	var skills: Variant=world.get("original_skills") if is_instance_valid(world) else null
	if skills!=null and skills.has_method("stat"):result["LFE"]=int(skills.stat("lfe"))
	return result

## Elixirs this character drank ("" without the consumable service).
static func elixir_count(hud: Object) -> String:
	var world: Variant=hud.get_parent() if hud is Node else null
	var service: Variant=world.get("consumable_service") if is_instance_valid(world) else null
	return str(int(service.elixirs_used)) if service!=null and service.get("elixirs_used")!=null else ""

## The value shown for stat row `code` (six from character_state, LFE/DTH).
static func stat_value(hud: Object, code: String) -> String:
	var state: Variant=hud.get("character_state") if is_instance_valid(hud) else null
	if state is Dictionary and state.has(code.to_lower()) and code in ["STR","DEX","CON","INT","WIS","CHA"]:return str(state[code.to_lower()])
	return str(extra_stat_values(hud).get(code,""))

## [[label, value]] the status sheet lists under stat `code` (none for
## CHA / LFE / DTH, which the sheet does not break down).
static func stat_lines(hud: Object, code: String) -> Array:
	var state: Variant=hud.get("character_state") if is_instance_valid(hud) else null
	var groups: Dictionary=preload("res://scripts/ui/original_ui/source_main_stat_detail_window.gd").groups(state if state is Dictionary else {})
	for group: Dictionary in groups.get("left",[]):
		if str(group.code)==code:return group.rows
	return []

static func _subtree(tree: Dictionary, offset: int) -> Array[int]:
	var result: Array[int]=[]
	_collect(Scene._node_at_offset(tree,offset),result)
	return result

static func _collect(node: Dictionary, result: Array[int]) -> void:
	if node.is_empty():return
	result.append(int(node.get("_offset",-1)))
	for child: Dictionary in node.get("children",[]):_collect(child,result)

func _stat_tapped(index: int) -> Dictionary:
	if not is_instance_valid(_stats) or not _stats.source_nodes.has(STAT_DETAIL):return _fail("source_character_stat_detail_unavailable")
	if index==_stat_selected:return _stat_detail_closed()
	var hud: Object=_hud.get_ref() if _hud!=null else null
	var code: String=str(STAT_NODES[index][0])
	_stat_selected=index
	for other: int in range(STAT_NODES.size()):_stats.set_bound_visible(int(STAT_NODES[other][2]),other==index)
	_stats.set_bound_text(STAT_DETAIL_TITLE,code)
	_stats.set_bound_text(STAT_DETAIL_VALUE,stat_value(hud,code))
	var rows: Dictionary=_fill_stat_lines(stat_lines(hud,code))
	if not rows.get("ok",false):return rows
	_stats.set_bound_visible(STAT_DETAIL,true)
	return {"ok":true,"handled":true,"stat":code,"lines":rows.rows,"game_state_written":false}

func _stat_detail_closed() -> Dictionary:
	_stat_selected=-1
	if is_instance_valid(_stats) and _stats.source_nodes.has(STAT_DETAIL):
		_stats.set_bound_visible(STAT_DETAIL,false)
		for row: Array in STAT_NODES:_stats.set_bound_visible(int(row[2]),false)
	return {"ok":true,"handled":true,"game_state_written":false}

func stat_detail_open() -> String:
	return str(STAT_NODES[_stat_selected][0]) if _stat_selected>=0 and is_instance_valid(_stats) else ""

## Rebuilds the card's list: one Detail_Text line (label, value) per row;
## a stat the sheet does not break down shows one "세부 능력치 없음" line.
func _fill_stat_lines(lines: Array) -> Dictionary:
	var list: Variant=_stats.source_nodes.get(STAT_DETAIL_LIST)
	var content: Variant=list.get_meta("source_list_content") if is_instance_valid(list) and list.has_meta("source_list_content") else null
	if not content is Node2D:return _fail("source_character_stat_detail_list_missing")
	for child: Node in (content as Node2D).get_children():
		content.remove_child(child)
		child.queue_free()
	if lines.is_empty():lines=[["세부 능력치 없음",""]]
	var top: float=150.0
	for index: int in range(mini(lines.size(),5)):
		var line: Array=lines[index]
		var row:=Scene.new()
		var built: Dictionary=row.configure_nodes(_pack,STAT_DETAIL_LINE,[LINE_PANEL,LINE_LABEL,LINE_VALUE],{LINE_PANEL:{"role":"consume"},LINE_LABEL:{"role":"source_text","text":str(line[0])},LINE_VALUE:{"role":"source_text","text":str(line[1])}})
		if not built.get("ok",false):row.free();return built
		var value: Variant=row.source_nodes.get(LINE_VALUE)
		if value is Node2D:(value as Node2D).position.x+=LINE_VALUE_SHIFT
		# Panel_Text is centred on the row origin (354 x 33): its lower-left
		# goes to (LINE_LEFT, top - step), Cocos y up.
		var bottom_left:=Vector2(LINE_LEFT,top-LINE_STEP*float(index+1))
		var at: Vector2=bottom_left+Vector2(177.0,16.5)
		row.position=Vector2(at.x,-at.y)
		(content as Node2D).add_child(row)
	return {"ok":true,"rows":mini(lines.size(),5)}

static func _slot_locked(state: Dictionary, record: Dictionary) -> bool:
	if record.is_empty():return false
	var id: String=str(record.get("instance_id",""))
	var ref: String=str(record.get("name",""))+("@@@"+id if not id.is_empty() else "")
	return bool(state.get("item_locks",{}).get(ref,false))

## The worn item's record with its owned item's present bless state.
static func _glint_record(state: Variant, record: Dictionary) -> Dictionary:
	var instances: Variant=state.get("item_instances") if state is Dictionary else null
	return BLESS_FX.owned_record(record,instances,str(record.get("instance_id","")))

## Only the slots of the page in view keep their glint running.
func _sync_glints(pages: Node2D) -> void:
	var page: Dictionary=pages._pages.get(_page_index,{})
	for key: String in _live_slots:
		var live: Dictionary=_live_slots[key]
		BLESS_FX.set_in_view(live.slot.source_nodes.get(Equipment.ICON),live.page==page.get("renderer"))

func refresh_equipment_icons() -> void:
	if is_open() and _mode=="equipment":_refresh_equipment(true)

## A stat or buff publication is not a window-open request. The mounted
## pages own the original nodes and their timelines for the entire visit.
func _refresh_equipment(refresh_icons: bool=false) -> Dictionary:
	var hud: Object=_hud.get_ref() if _hud!=null else null
	if hud==null or not is_instance_valid(_page_view):return _fail("source_character_original_mount_unavailable")
	var side: Object=hud.get("lineage_side_ui")
	var state: Dictionary=hud.get("character_state")
	if not is_instance_valid(side) or not state.get("equipped_items") is Dictionary:return _fail("source_equipment_current_owner_model_required")
	var changed: int=0
	var synced: bool=false
	for key: String in _live_slots:
		var live: Dictionary=_live_slots[key]
		var row: Dictionary=live.row
		var record: Variant=state.equipped_items.get(key,{})
		if not record is Dictionary:return _fail("source_equipment_existing_record_invalid")
		if key=="rune2":
			var visible: bool=state.get(Equipment.SLOT_EXPANDERS.RUNE_KEY,false)
			if live.page.source_nodes[row.source_project_offset].visible!=visible:
				live.page.set_bound_visible(row.source_project_offset,visible)
		var locked:=_slot_locked(state,record)
		var replaced: bool=row.record!=record
		var glint: Dictionary=_glint_record(state,record)
		# 축복 부여 changes the owned item, not the worn slot's record.
		if not replaced and live.locked==locked and (not refresh_icons or record.is_empty()):
			var worn_icon: Variant=live.slot.source_nodes.get(Equipment.ICON)
			if worn_icon is Node2D and worn_icon.visible and BLESS_FX.wanted(glint)!=BLESS_FX.shown_panel(worn_icon):
				var before: String=BLESS_FX.shown_panel(worn_icon)
				if BLESS_FX.apply(worn_icon,glint)!=before:changed+=1
			continue
		# Once per pass, before the first rebound button.
		if not synced:
			synced=true
			side.sync_original_equipment_actions(state)
		# A lock changes the item action, not the original slot picture.
		var refresh_art: bool=replaced or refresh_icons
		live.locked=locked
		var slot: Node2D=live.slot
		var button: Node=slot.source_nodes[Equipment.BUTTON].get_meta("source_button")
		var icon: Node2D=slot.source_nodes[Equipment.ICON]
		button.rebind_activation(_equipment.empty_slot.bind(key,row.source_name) if record.is_empty() else _equipment.activate.bind(key))
		changed+=1
		if not refresh_art:continue
		slot.clear_bound_source_scene(Equipment.ICON)
		var shown:=false
		if not record.is_empty():
			var image: Dictionary=_equipment.picture(live.member,row.source_project_offset,key,record)
			if image.get("ok",false) and slot.set_bound_source_visual_result(Equipment.ICON,image).get("ok",false):
				shown=slot.set_bound_visible(Equipment.ICON,true).get("ok",false)
		BLESS_FX.apply(icon,glint if shown else {})
		var enhance: String=Equipment.enhance_text(record)
		if enhance!=Equipment.enhance_text(row.record):
			slot.set_bound_text(Equipment.AMOUNT,enhance)
			slot.set_bound_visible(Equipment.AMOUNT,not enhance.is_empty())
		row.record=record.duplicate(true)
	_sync_glints(_page_view)
	var world: Node=hud.get_parent()
	if _live_set>=0 and world.has_method("equipment_set_active"):
		var active: int=world.equipment_set_active()
		if active!=_live_set:
			var info: Dictionary=_scene.project_player([PROJECT,EQUIP_PROJECT])
			if not info.get("ok",false):return info
			for i: int in EQUIP_SETS.size():
				info.player.set_bound_visible(EQUIP_SETS[i][1],i!=active)
				info.player.set_bound_visible(EQUIP_SETS[i][3],i==active)
			_live_set=active
	if _cards!=null:_cards.refresh()
	return {"ok":true,"handled":true,"tab":"equipment","changed_slots":changed,"game_state_written":false}

func refresh() -> Dictionary:
	if not is_open():return _fail("source_character_stats_not_open")
	if _mode=="equipment":
		return _refresh_equipment()
	if _mode=="nickname":
		var owner: Object=_hud.get_ref() if _hud!=null else null
		if owner!=null and _nickname_inputs(owner.get_parent())==_nick_inputs:
			return {"ok":true,"handled":true,"tab":"nickname","game_state_written":false}
		var nick_parent: Object=_parent.get_ref() if _parent!=null else null
		return open_nickname(nick_parent) if nick_parent!=null else _fail("source_character_original_mount_unavailable")
	var hud: Object=_hud.get_ref() if _hud!=null else null
	var owner_actions: Dictionary=_owner_actions_supported(hud)
	if not owner_actions.get("ok",false):close();return owner_actions
	_refresh_extra_stats(hud)
	var model: Dictionary=Stats.snapshot(hud)
	if not model.get("ok",false):close();return model
	var nodes: Variant=_stats.get("source_nodes") if is_instance_valid(_stats) else null
	if nodes is Dictionary and is_instance_valid(nodes.get(STAT_POINTS_NEW)):(nodes[STAT_POINTS_NEW] as Node2D).visible=_unspent_points(hud)>0
	if model["values"]==_model:return {"ok":true,"handled":true,"read_only":true,"partial_source_scene":true}
	var result: Dictionary=Stats.refresh(_stats,hud)
	if not result.get("ok",false):close();return result
	_model=result["values"].duplicate(true)
	return result

## LFE / DTH texts and an open stat card follow the current totals.
func _refresh_extra_stats(hud: Object) -> void:
	if not is_instance_valid(_stats):return
	var extra: Dictionary=extra_stat_values(hud)
	for row: Array in STAT_NODES:
		if extra.has(row[0]) and _stats.source_nodes.has(int(row[6])):_stats.set_bound_text(int(row[6]),str(extra[row[0]]))
	if _stats.source_nodes.has(STAT_ELIXIR_VALUE):_stats.set_bound_text(STAT_ELIXIR_VALUE,elixir_count(hud))
	if _stat_selected>=0 and _stats.source_nodes.has(STAT_DETAIL):
		var code: String=str(STAT_NODES[_stat_selected][0])
		_stats.set_bound_text(STAT_DETAIL_VALUE,stat_value(hud,code))
		_fill_stat_lines(stat_lines(hud,code))

## --- 호칭 tab ---------------------------------------------------------------

## The 호칭 tab pair: On while the nickname page is open, Off (tap) otherwise.
## Without the title runtime the tab keeps its authored hidden look.
func _add_nick_tab(scope: Array[int], bindings: Dictionary, active: bool) -> void:
	if _titles()==null or not _pack.manifest.get("scenes",{}).has(NICK_MEMBER):return
	for index: int in range(2):
		scope.append(NICK_TABS[index])
		scope.append(NICK_TAB_LABELS[index])
		bindings[NICK_TABS[index]]={"role":"button","visible":active if index==0 else not active,"activate":Callable(self,"_nickname_requested")}
		bindings[NICK_TAB_LABELS[index]]={"role":"static_source_text"}

func _titles() -> Object:
	var hud: Object=_hud.get_ref() if _hud!=null else null
	var world: Variant=hud.get_parent() if hud is Node else null
	var titles: Variant=world.get("titles") if is_instance_valid(world) else null
	return titles if titles is Object and titles.get("source")!=null and str(titles.source.problem).is_empty() else null

func _nickname_requested() -> Dictionary:
	var parent: Object=_parent.get_ref() if _parent!=null else null
	if parent==null:return _fail("source_character_original_mount_unavailable")
	if _mode=="nickname":return {"ok":true,"handled":true}
	return open_nickname(parent)

# Compare the source state, not the subset of rows visible on one page.
static func _nickname_inputs(world: Object) -> Array:
	var titles: Variant=world.get("titles")
	var held: Variant=world.get("item_appellation523")
	return [titles.state if titles!=null else {},held.active() if held!=null and held.has_method("active") else {}]

## [{kind, index, name, info, active, buff:[label, value]}] for the held titles.
static func nickname_rows(world: Object) -> Array:
	var rows: Array=[]
	var titles: Variant=world.get("titles") if is_instance_valid(world) else null
	if titles!=null and titles.get("source")!=null and str(titles.source.problem).is_empty():
		var state: Dictionary=titles.state
		var personal: Dictionary=titles.personal.data(state)
		var shown: bool=bool(state.get("display",false))
		var active_personal: int=int(personal.get("active",-1))
		if not state.get("achieved",[]).is_empty() and not titles.source.stages.is_empty():
			var stage: Dictionary=titles.source.stages[state.achieved.size()-1]
			var buff: Array=[]
			var totals: Dictionary=titles.totals()
			for kind: String in totals:
				buff=[titles.effect_label(kind),_signed(float(totals[kind]))]
				break
			var active: bool=shown and active_personal<0
			rows.append({"kind":"stage","index":-1,"name":str(stage.get("display_name",stage.get("name",""))),"info":"사용 중" if active else "작위 호칭","active":active,"buff":buff})
		var names: Array=personal.get("names",[])
		for index: int in range(names.size()):
			var active: bool=shown and active_personal==index
			rows.append({"kind":"personal","index":index,"name":str(names[index]),"info":"사용 중" if active else "개인 호칭","active":active,"buff":[]})
	var appellation: Variant=world.get("item_appellation523") if is_instance_valid(world) else null
	if appellation!=null and appellation.has_method("active"):
		var held: Dictionary=appellation.active()
		if not held.is_empty():
			var buff: Array=[]
			for key: String in held.get("values",{}):
				buff=[_appellation_label(key),_signed(float(held.values[key]))]
				break
			rows.append({"kind":"held","index":-1,"name":str(held.get("name","")),"info":"보유 칭호 적용 중","active":true,"buff":buff})
	return rows

static func _signed(value: float) -> String:
	var text: String=str(int(value)) if is_equal_approx(value,roundf(value)) else "%.1f" % value
	return ("+" if value>0.0 else "")+text

const APPELLATION_LABELS: Dictionary={"xp":"경험치","pve_damage_reduction":"대미지 감소","pve_damage_reduction_pct":"대미지 감소 %","damage_reduction":"리덕션","melee_accuracy":"근거리 명중","ranged_accuracy":"원거리 명중","magic_accuracy":"마법 명중","def":"AC","mr":"MR","attack_speed":"공격 속도","move_speed":"이동 속도",
	"hp_flat":"최대 HP","ranged_evasion":"원거리 회피력","ain_saving_pct":"축복 소모 감소 %","stun_resistance":"스턴 내성 %","pvp_damage_reduction":"PVP 리덕션","pvp_reduction_ignore":"PVP 리덕션 무시","pvp_damage_pct":"PVP 대미지 증가 %"}

static func _appellation_label(key: String) -> String:
	return str(APPELLATION_LABELS.get(key,key))

## UIStaticTextData_Korean CHARACTERINFO_NICKNAME_PAGE_B is the personal
## selector, not the overflow of A. Preserve the index into the saved names.
static func nickname_page(rows: Array, personal: bool) -> Array:
	return rows.filter(func(row: Dictionary) -> bool: return (row.kind=="personal")==personal)

## The HUD consumes otherwise unclaimed character touches before GUI
## delivery. Use the same PageView rectangle when the list has no rows.
func route_nickname_page(event: InputEvent) -> bool:
	if _mode!="nickname" or not is_instance_valid(_nick_area):return false
	if event is InputEventScreenTouch and event.pressed and not event.canceled:
		var local: Vector2=_nick_area.get_global_transform_with_canvas().affine_inverse()*event.position
		if not Rect2(Vector2.ZERO,_nick_area.size).has_point(local):return false
	elif event.index!=_nick_finger:return false
	_nick_input(event)
	return true

func _nick_input(event: InputEvent) -> void:
	if _mode!="nickname" or not is_open():return
	if event is InputEventScreenDrag:
		if event.index==_nick_finger:_nick_delta+=event.relative
		return
	if not event is InputEventScreenTouch:return
	if event.pressed and not event.canceled:
		_nick_finger=event.index
		_nick_delta=Vector2.ZERO
		return
	if event.index!=_nick_finger:return
	_nick_finger=-1
	if event.canceled or absf(_nick_delta.x)<60.0 or absf(_nick_delta.x)<=absf(_nick_delta.y):return
	var personal: bool=_nick_delta.x<0.0
	if personal==_nick_personal_page:return
	var parent: Object=_parent.get_ref() if _parent!=null else null
	if parent!=null:
		_nick_personal_page=personal
		open_nickname(parent)

func open_nickname(parent: Node) -> Dictionary:
	var hud: Object=_hud.get_ref() if _hud!=null else null
	if hud==null or not is_instance_valid(parent):return _fail("source_character_original_mount_unavailable")
	if _titles()==null:return _fail("source_character_nickname_titles_unavailable")
	if not _pack.manifest.get("scenes",{}).has(NICK_MEMBER):return _fail("source_character_nickname_member_missing")
	var titles: Object=_titles()
	var locked: bool=_nick_personal_page and not titles.personal.unlocked(titles.state)
	var rows: Array=[] if locked else nickname_page(nickname_rows(hud.get_parent()),_nick_personal_page)
	close()
	var scope: Array[int]=CHROME.duplicate()
	scope.append(CLOSE)
	scope.append(NICK_PROJECT)
	var nick_scope: Array[int]=[NICK_LIST_BG,NICK_BTN_BG,NICK_DECO,NICK_MESSAGE]
	nick_scope.append(NICK_PAGES)
	nick_scope.append_array(NICK_DOTS)
	nick_scope.append_array(NICK_LIST_BUTTON)
	nick_scope.append_array(NICK_PERSONAL)
	var nick_bindings: Dictionary={NICK_MESSAGE:{"role":"static_source_text","visible":rows.is_empty()},
		NICK_LIST_BUTTON[0]:{"role":"button","activate":Callable(self,"_nickname_list_requested")},NICK_LIST_BUTTON[1]:{"role":"static_source_text"},
		NICK_PERSONAL[0]:{"role":"button","activate":Callable(self,"_personal_requested")},NICK_PERSONAL[2]:{"role":"static_source_text"},NICK_PERSONAL[5]:{"role":"static_source_text"}}
	var applied: bool=nickname_rows(hud.get_parent()).any(func(row: Dictionary) -> bool: return row.kind=="personal" and bool(row.active))
	nick_bindings[NICK_PERSONAL[1]]={"visible":not applied}
	nick_bindings[NICK_PERSONAL[4]]={"visible":applied}
	nick_bindings[NICK_PAGES]={"role":"source_pages","input":Callable(self,"_nick_input")}
	for i: int in NICK_DOTS.size():
		nick_bindings[NICK_DOTS[i]]={"visible":_nick_personal_page==(i==1 or i==2)}
	if locked:nick_bindings[NICK_MESSAGE]={"role":"source_text","text":"작위 계급 남작Ⅰ 달성 시\n개인 호칭을 사용할 수 있습니다.","visible":true}
	var bindings: Dictionary={22036:{"role":"consume"},CLOSE:{"role":"button","activate":Callable(self,"_close_requested")},NICK_PROJECT:{"role":"project","visible":true,"source_node_offsets":nick_scope,"bindings":nick_bindings}}
	for pair: Array in [[EQUIP_TABS,[16612,14460],Callable(self,"_equipment_requested")],[STATS_TABS,[11568,9464],Callable(self,"_stats_tab_requested")]]:
		for index: int in range(2):
			scope.append(pair[0][index])
			scope.append(pair[1][index])
			bindings[pair[0][index]]={"role":"button","visible":index==1,"activate":pair[2]}
			bindings[pair[1][index]]={"role":"static_source_text"}
	_add_nick_tab(scope,bindings,true)
	var next:=Scene.new()
	var result: Dictionary=next.configure_nodes(_pack,PARENT,[PROJECT],{PROJECT:{"role":"project","source_node_offsets":scope,"bindings":bindings}})
	if not result.get("ok",false):next.free();return result
	var page: Dictionary=next.project_player([PROJECT,NICK_PROJECT])
	if not page.get("ok",false):next.free();return page
	var authored:=false
	if _nick_personal_page:
		if personal_page==null:
			var candidate:=PersonalPage.new()
			if candidate.setup(_pack,self,hud):personal_page=candidate
		if personal_page!=null:
			authored=personal_page.mount(page.player,titles)
			if authored:
				for offset:int in [NICK_LIST_BG,NICK_MESSAGE]:
					if page.player.source_nodes.has(offset):page.player.source_nodes[offset].hide()
	var built: Dictionary={"ok":true} if authored else _build_nick_rows(page.player,rows)
	if not built.get("ok",false):next.free();return built
	var all: Dictionary=next.project_player([PROJECT])
	if not all.get("ok",false):next.free();return all
	var bounds: Control=_background_input(all.player)
	if bounds==null:next.free();return _fail("source_character_original_background_input_missing")
	result=next.play("CharacterInfo_All_On",false)
	if not result.get("ok",false):next.free();return result
	parent.add_child(next)
	next.z_index=150
	_scene=next
	_bounds=bounds
	_nick_inputs=_nickname_inputs(hud.get_parent()).duplicate(true)
	_mode="nickname"
	_nick_area=page.player.source_nodes[NICK_PAGES].get_meta("source_pages")._input_area
	_nick_rows=rows
	_parent=weakref(parent)
	return {"ok":true,"handled":true,"member":ALL,"tab":"nickname","rows":rows.size(),"partial_source_scene":true,"complete_screen_contract":false,"game_state_written":false}

## One Nd_List/Btn_Select copy per row, 55 px apart, on the page's own origin.
func _build_nick_rows(page: Node2D, rows: Array) -> Dictionary:
	var tree: Dictionary=_pack.scene(NICK_MEMBER).get("nodeTree",{})
	var row_scope: Array[int]=_subtree(tree,NICK_ROW)
	for index: int in range(mini(rows.size(),NICK_ROWS_MAX)):
		var row: Dictionary=rows[index]
		var buff: Array=row.get("buff",[])
		var bindings: Dictionary={NICK_ROW:{"role":"button","activate":Callable(self,"_nick_row_tapped").bind(index)},
			NICK_NAME:{"role":"source_text","text":str(row.name)},NICK_INFO:{"role":"source_text","text":str(row.info)},
			NICK_BUFF_LIST:{"role":"source_list","row_offsets":[NICK_BUFF]},NICK_BUFF:{"visible":not buff.is_empty()},
			NICK_BUFF_LABEL:{"role":"source_text","text":str(buff[0]) if not buff.is_empty() else ""},
			NICK_BUFF_VALUE:{"role":"source_text","text":str(buff[1]) if not buff.is_empty() else ""}}
		for glow: int in NICK_ROW_GLOW:bindings[glow]={"visible":bool(row.active)}
		var scene:=Scene.new()
		var result: Dictionary=scene.configure_nodes(_pack,NICK_MEMBER,row_scope,bindings)
		if not result.get("ok",false):scene.free();return result
		var button: Node=scene.source_nodes[NICK_ROW].get_meta("source_button")
		button.set_meta(NickRouter.DRAG_META,Callable(self,"_nick_input"))
		scene.position.y=NICK_ROW_STEP*float(index)
		scene.set_meta("source_nickname_row",index)
		page.add_child(scene)
	return {"ok":true}

func nickname_row_count() -> int:
	return _nick_rows.size() if _mode=="nickname" else 0

func _nick_row_tapped(index: int) -> Dictionary:
	var hud: Object=_hud.get_ref() if _hud!=null else null
	var titles: Object=_titles()
	if titles==null or index<0 or index>=_nick_rows.size():return _fail("source_character_nickname_row_unavailable")
	var row: Dictionary=_nick_rows[index]
	var revision: int=int(titles.state.get("revision",0))
	var result: Dictionary={}
	match str(row.kind):
		"stage":
			if bool(row.active):result=titles.toggle_display(revision)
			elif int(titles.personal.data(titles.state).get("active",-1))>=0:result=titles.personal.use_highest(revision)
			else:result=titles.toggle_display(revision)
		"personal":
			var color: int=int(titles.personal.data(titles.state).get("color_rule",0))
			var colors: Array=titles.personal.colors(titles.state)
			var known: bool=false
			for entry: Dictionary in colors:known=known or int(entry.id)==color
			if not known and not colors.is_empty():color=int(colors[0].id)
			result=titles.toggle_display(revision) if bool(row.active) else titles.personal.activate(int(row.index),color,revision)
		_:result={"ok":false,"message":"보유 칭호는 아이템을 보유하는 동안 자동으로 적용됩니다."}
	if hud!=null and hud.has_method("show_message") and not str(result.get("message","")).is_empty():hud.call("show_message",str(result.message))
	if result.get("ok",false) and _mode=="nickname":refresh()
	return result

func _nickname_list_requested() -> Dictionary:
	var hud: Object=_hud.get_ref() if _hud!=null else null
	if hud==null or not hud.has_method("open_titles523"):return _fail("source_character_titles_window_unavailable")
	_close_requested()
	hud.call("open_titles523")
	return {"ok":true,"handled":true,"titles_window_requested":true}

func _personal_requested() -> Dictionary:
	var hud: Object=_hud.get_ref() if _hud!=null else null
	if hud==null or not hud.has_method("open_personal_title523"):return _fail("source_character_personal_title_unavailable")
	var parent: Object=_parent.get_ref() if _parent!=null else null
	if parent!=null:
		_nick_personal_page=true
		var opened:=open_nickname(parent)
		if opened.get("ok",false) and personal_page!=null and personal_page.is_open():return opened
	_close_requested()
	hud.call("open_personal_title523")
	return {"ok":true,"handled":true,"personal_title_requested":true}

func presentation() -> Dictionary:
	return {"scene":_scene,"gesture_bounds":_bounds,"partial_source_scene":true}

func blocks_point(point: Vector2) -> bool:
	if not is_open() or not is_instance_valid(_bounds) or not _bounds.is_visible_in_tree() or not point.is_finite():return false
	var local: Vector2=_bounds.get_global_transform_with_canvas().affine_inverse()*point
	return Rect2(Vector2.ZERO,_bounds.size).has_point(local)

func is_open() -> bool:
	return is_instance_valid(_scene) and not _scene.is_queued_for_deletion()

func close() -> void:
	if personal_page!=null:personal_page.close()
	if _cards!=null:_cards.close()
	_live_slots.clear()
	_live_set=-1
	_nick_inputs.clear()
	var previous: Node2D=_scene
	_scene=null
	_stats=null
	_bounds=null
	_page_view=null
	_dots=[]
	_page_finger=-1
	_stat_selected=-1
	_nick_area=null
	_nick_rows=[]
	_nick_finger=-1
	_mode=""
	_model.clear()
	if is_instance_valid(previous) and not previous.is_queued_for_deletion():
		previous.hide()
		previous.queue_free()

func _close_requested() -> Dictionary:
	close()
	closed.emit()
	return {"ok":true,"closed":true,"game_state_written":false}

func _equipment_requested() -> Dictionary:
	close()
	return_to_equipment_requested.emit()
	return {"ok":true,"existing_equipment_caller_requested":true,"game_state_written":false}

func _stats_requested() -> Dictionary:
	return refresh()

func _detail_requested() -> Dictionary:
	var hud: Object=_hud.get_ref() if _hud!=null else null
	if hud==null or not hud.has_method("open_detailed_status"):return _fail("source_character_existing_detail_caller_unavailable")
	hud.call("open_detailed_status")
	return {"ok":true,"existing_detail_caller_requested":true,"game_state_written":false}

func _stat_points_requested() -> Dictionary:
	var hud: Object=_hud.get_ref() if _hud!=null else null
	if hud==null or not hud.has_method("open_stat_distribution"):return _fail("source_character_stat_distribution_unavailable")
	hud.call("open_stat_distribution")
	return {"ok":true,"existing_stat_distribution_requested":true,"game_state_written":false}

static func _unspent_points(hud: Object) -> int:
	var state: Variant=hud.get("character_state") if is_instance_valid(hud) else null
	return int(state.get("stat_points",0)) if state is Dictionary else 0

## Unspent points no longer send the player to the TWILIGHT window: the
## original 능력치 엘릭서 button opens the original stat investment page
## (source_main_stat_window.gd, Elixir_Tab_StatInfo_Group_Stat).
static func _owner_actions_supported(hud: Object) -> Dictionary:
	if not is_instance_valid(hud):return _fail("source_character_existing_host_unavailable")
	var state: Variant=hud.get("character_state")
	if not state is Dictionary or typeof(state.get("stat_points"))!=TYPE_INT:return _fail("source_character_existing_stat_points_required")
	return {"ok":true}

static func _fail(code: String) -> Dictionary:
	return {"ok":false,"handled":false,"code":code}
