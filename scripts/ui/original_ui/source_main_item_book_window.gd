extends "res://scripts/ui/original_ui/source_main_window_kit.gd"
## The original 523 아이템 컬렉션 window (ItemBook_All) over the original
## ItemBook tables: world.item_book523 (scripts/collections/item_book523_*.gd,
## ItemBookCollection by MainTabType: 미확인 / 확인 / 던전 / 이벤트 / 레벨 /
## 연금; the 혈맹 tab is online-only and not listed) and the 96레벨 증표
## collections of the existing growth96 feature (레벨 tab,
## scripts/progression/growth96_source.gd). Each tab button lists its
## collections; 전체 lists them all.
##
## Each collection is one ItemBook_List_Button row (name (등록/전체), 완성 and
## 추천 badges, effect text) with one ItemBook_Slot per card (the original
## item's own icon (no name: the original Text_ItemName stays hidden), Item_Own
## when registered, Item_Possible when the bag holds at least one copy (a card
## needing N copies is filled in steps, 일부 등록, shown as 등록/N); an unregistered card's
## icon is gray and softly blurred). A slot opens its authored detail pane;
## its registration button uses the existing quote, confirmation and save.
## The right side shows the rows' effects (ItemBook_List_Effect) or 컬렉션 현황.
## The 523 category and effect tables feed the original sidebar and filter
## popup. Large lists mount just the rows in and around the authored clip.
const ROOT="UI/ItemBook/ItemBook_All.csb"
const ROW="UI/ItemBook/ItemBook_List_Button.csb"
const SLOT="UI/ItemBook/ItemBook_Slot.csb"
const EFFECT_ROW="UI/ItemBook/ItemBook_List_Effect.csb"
const REPLACE="UI/ItemBook/ItemBook_Popup_Replace.csb"
const REPLACE_PROJECT=444
const REPLACE_ROOT=148
const FILTER="UI/ItemBook/ItemBook_Tab_Filter.csb"
const FILTER_PROJECT=2320
const FILTER_ROOT=212
const FILTER_CHECKBOX="Nd_All/"
const GRADES="UI/CommonUi/Common_ButtonSet_Grade.csb"
const NOTICE_ATLAS="UI/UI_Resource/Atlas_Common.plist"
const Images=preload("res://scripts/ui/source523_image_assets.gd")
const SourceMaterial=preload("res://scripts/ui/original_ui/source_material.gd")
const Growth96Source=preload("res://scripts/progression/growth96_source.gd")
const Search=preload("res://scripts/ui/original_ui/source_main_inventory_search.gd")
const QueryEdit=preload("res://scripts/ui/native_touch_line_edit.gd")
const ItemInfo=preload("res://scripts/ui/original_ui/source_reward_item_info.gd")
const Tooltip=preload("res://scripts/ui/original_ui/source_main_item_tooltip.gd")
const Acquisition=preload("res://scripts/acquisition523/item_acquisition523.gd")
const AcquisitionPopup=preload("res://scripts/ui/original_ui/source_main_acquisition_popup.gd")
const EffectRowInput=preload("res://scripts/ui/original_ui/source_button.gd")
const TradeWindow=preload("res://scripts/ui/original_ui/source_main_trade_window.gd")
## The 거래소 시세 panel is open (CheckBox_Trade) and its market runtime.
var market_open: bool=false
var _market_runtime: RefCounted
const FilterData=preload("res://scripts/ui/original_ui/source_main_item_book_filters.gd")
const FAVORITES_KEY="item_book_favorites"
const EFFECTS_KEY="item_book_effect_filter"
const T="ItemBook_Tab_Collection/"
const INFO=T+"Nd_Info_Set/ItemInfo/"
const COLLECTION_LIST=T+"Nd_Collection/ListView_Button"
const EFFECT_LIST=T+"Nd_Info_Set/Nd_Info_Effect/ListView_Effect"
const GRADE_LIST=T+"Nd_Tab/ListView_Class"
const KEY_FILTER="/ItemBookEffectFilter/ListView"
const TABS: Array[String]=["Btn_All","Btn_UnIdentified","Btn_Identified","Btn_Dungeon","Btn_Event","Btn_Level","Btn_Alchemy"]
const GROWTH96_TABS: Array[String]=["Btn_All","Btn_Level"]
## Authored notice (red dot) names a tab button may carry (Sp_New as in the
## skill / clan tabs, Sp_RedDot as in the dungeon tiles).
const TAB_NOTICE_NODES: Array[String]=["Sp_New","Sp_RedDot"]
## Common_Slot nodes hidden as authored that a collection slot never turns on.
const UNUSED_SLOT_NODES: Array[String]=["Nd_Properties","Nd_Properties_Smelt","Nd_Lock","Nd_Wrong","Sp_Select","Sp_Center","Sp_Left_Top","Sp_Left_Middle","Sp_Right_Top","Sp_Left_Bottom","Text_Amount","Label_Center","Sp_Random","Sp_Choice","Sp_Infinity","Sp_Check","Img_Enchant","Sp_Pause","Btn_Probability","Btn_Detail","Nd_Collected"]
var showing_status: bool=false
const STATES: Array[String]=["전체","진행 중","완성","미완성","즐겨찾기"]
var state: int=0
var tab: String="Btn_All"
var _shown: Array=[]
var _tab_rows: Array=[]
var _filter_data: RefCounted
var _category: int=0
var _categories: Array[Dictionary]=[]
var _effect_ids: Array[int]=[]
var _draft_effect_ids: Array[int]=[]
var _filter_panel: Node2D
var _filter_nodes: Dictionary={}
var _focus_item_class_id: int=0
var _focus_item_uid: String=""
var _focus_registration_only: bool=false
var _query: String=""
var _search: RefCounted
var _search_editor: LineEdit
var _selected_slot: Array[String]=[]
var _detail: Dictionary={}
## The shown item detail leaves out the item description (it did not fit).
var _detail_brief: bool=false
var _effect_focus: String=""
var _effect_detail: Dictionary={}
const EFFECT_DETAIL="Nd_Info_Set/EffectInfo/"
const EFFECT_DETAIL_LIST=T+EFFECT_DETAIL+"ListView_EffectList"
var _choosing_replacement: bool=false
var _replacement_id: int=0

func required_members() -> Array[String]:
	return [ROOT,ROW,SLOT,EFFECT_ROW]

func _root_member() -> String:
	return ROOT

func _runtime() -> Object:
	var owner: Object=world()
	return owner.get("growth96") if owner!=null else null

func _book() -> Object:
	var owner: Object=world()
	return owner.get("item_book523") if owner!=null else null

func _growth96_ready() -> bool:
	var runtime: Object=_runtime()
	return runtime!=null and bool(runtime.snapshot().get("ready",false))

func _book_ready() -> bool:
	var book: Object=_book()
	return book!=null and bool(book.prepare())

func open(parent: Node, item_class_id: int=0, uid: String="", registration_only: bool=false) -> Dictionary:
	if _runtime()==null and _book()==null:return _fail("source_item_book_runtime_unavailable")
	if not _book_ready() and not _growth96_ready():return _fail("source_item_book_source_unavailable")
	if item_class_id>0 and (_book()==null or not _book().has_collection_item(item_class_id)):
		return _fail("source_item_book_has_no_matching_collection")
	if registration_only and not _book().has_bag_registration(item_class_id,uid):
		return _fail("source_item_book_has_no_registration")
	_focus_item_class_id=item_class_id
	_focus_item_uid=uid
	_focus_registration_only=registration_only
	showing_status=false
	state=0
	tab="Btn_All"
	_query=""
	_category=0
	_effect_ids.clear()
	_filter_data=null
	_selected_slot.clear()
	_effect_focus=""
	_choosing_replacement=false
	return open_window(parent)

func close() -> void:
	_close_search()
	_close_effect_filter()
	if is_instance_valid(_search_editor):_search_editor.queue_free()
	_search_editor=null
	super.close()

func search_is_open() -> bool:
	return _search!=null and _search.is_open()

func search_presentation() -> Dictionary:
	return _search.presentation() if search_is_open() else {}

func focus_search_at(point: Vector2) -> bool:
	return search_is_open() and _search.focus_input_at(point)

func _close_search() -> void:
	if _search!=null:_search.close()
	_search=null

func _open_search() -> Dictionary:
	var parent: Object=_parent.get_ref() if _parent!=null else null
	if not is_instance_valid(parent) or not Search.supports_item_book(_pack):return _fail("source_item_book_keypad_unavailable")
	if search_is_open():return {"ok":true}
	if not is_instance_valid(_search_editor):
		_search_editor=QueryEdit.new()
		_search_editor.name="ItemBookSearchInput"
		_search_editor.hide()
		parent.add_child(_search_editor)
		_search_editor.text_submitted.connect(_submit_search)
	_search_editor.text=_query
	_search=Search.new()
	var configured: Dictionary=_search.configure_item_book(_pack,self,_search_editor)
	var opened: Dictionary=_search.open(parent) if configured.get("ok",false) else configured
	if not opened.get("ok",false):_close_search()
	return opened

func _submit_search(_text: String) -> void:
	if search_is_open():_search.apply_query()

func apply_search_query(text: String) -> Dictionary:
	if not is_open() or not search_is_open():return _fail("source_item_book_search_closed")
	_close_search()
	_query=text.strip_edges()
	_selected_slot.clear()
	_reset_collection_scroll()
	return _stage()

func _reset_search() -> Dictionary:
	if _query.is_empty() and _focus_item_class_id==0 and _effect_ids.is_empty() and _category==0:return {"ok":true}
	_query=""
	_focus_item_class_id=0
	_focus_item_uid=""
	_focus_registration_only=false
	_selected_slot.clear()
	_effect_ids.clear()
	_category=0
	_reset_collection_scroll()
	return _stage()

func _reset_collection_scroll() -> void:
	for key: String in _scrolls:
		if key.ends_with("/"+COLLECTION_LIST) or key.ends_with("/"+EFFECT_LIST):
			_scrolls[key].value=0.0

func _search_matches(row: Dictionary) -> bool:
	if str(row.name).containsn(_query):return true
	var book: Object=_book()
	if str(row.get("owner",""))!="item_book523" or book==null:return false
	# Match the original names of every valid alternative, including one
	# that is neither the default icon nor currently owned.
	var owner: Object=world()
	for card: Dictionary in book.source.registration(str(row.id)).get("cards",[]):
		for option: Dictionary in card.items:
			var item_id: int=int(option.item_class_id)
			var record: Dictionary=ItemInfo.record_of(owner,item_id)
			var name_value: String=str(record.get("name","")).get_slice(" · 원본#",0)
			if name_value.is_empty():name_value=book.source.item_name(item_id)
			if name_value.containsn(_query):return true
	return false

func _favorite_key(row: Dictionary) -> String:
	return "%s:%s" % [str(row.get("owner","")),str(row.id)]

func _favorites() -> Dictionary:
	var owner: Object=world()
	var preferences: Variant=owner.get("ui_preferences") if owner!=null else null
	var saved: Variant=preferences.get(FAVORITES_KEY) if preferences is Dictionary else null
	return saved if saved is Dictionary else {}

func _toggle_favorite(key: String) -> Dictionary:
	if _dragged():return {"ok":true,"ignored_after_drag":true}
	var owner: Object=world()
	if owner==null or not owner.has_method("_request_deferred_save"):return _fail("source_item_book_favorite_unavailable")
	var favorites: Dictionary=_favorites().duplicate()
	if favorites.get(key,false):favorites.erase(key)
	else:favorites[key]=true
	owner.ui_preferences[FAVORITES_KEY]=favorites
	owner._request_deferred_save()
	return _stage()

## The collections the sort state shows (진행 중: started, not complete).
static func filtered(collections: Array, state_index: int, favorites: Dictionary={}) -> Array:
	var found: Array=[]
	for row: Dictionary in collections:
		var done: bool=bool(row.get("complete",false))
		# 진행 중 also lists a row whose only progress is a 일부 등록 card.
		if state_index==1 and (done or (int(row.get("registered",0))==0 and int(row.get("partial",0))==0)):continue
		if state_index==2 and not done:continue
		if state_index==3 and done:continue
		if state_index==4:
			var id: String=str(row.get("id",""))
			if id.is_empty() or not favorites.get("%s:%s" % [str(row.get("owner","")),id],false):continue
		found.append(row)
	if state_index!=1:return found
	var order: Array[Vector2i]=[]
	for index: int in found.size():
		var row: Dictionary=found[index]
		order.append(Vector2i(int(row.get("required",0))-int(row.get("registered",0)),index))
	order.sort_custom(func(a: Vector2i,b: Vector2i) -> bool:return a.y<b.y if a.x==b.x else a.x<b.x)
	return order.map(func(entry: Vector2i) -> Dictionary:return found[entry.y])

## A row with a card that can be registered now: an open card the bag holds
## (item_book523 "possible"), or an open 증표 card while a token is held.
static func registrable(row: Dictionary, tokens: int=0) -> bool:
	if bool(row.get("complete",false)):return false
	var growth: bool=str(row.get("owner",""))=="growth96"
	for card: Dictionary in row.get("cards",[]):
		if bool(card.get("registered",false)):continue
		if (tokens>0) if growth else bool(card.get("possible",false)):return true
	return false

## Registrable rows first, each group in its given order.
static func registrable_first(rows: Array, tokens: int=0) -> Array:
	var first: Array=[]
	var rest: Array=[]
	for row: Dictionary in rows:
		if registrable(row,tokens):first.append(row)
		else:rest.append(row)
	first.append_array(rest)
	return first

## Tab button -> true when that tab lists a registrable collection (the
## runtime's cached summary; growth96 counts on 레벨 / 전체).
func tab_notices() -> Dictionary:
	var book: Object=_book()
	if book!=null and book.has_method("registrable_summary"):
		return book.registrable_summary(false).get("tabs",{})
	return {}

func _cycle_state() -> Dictionary:
	state=(state+1)%STATES.size()
	_selected_slot.clear()
	_reset_collection_scroll()
	return _stage()

func _select_tab(button: String) -> Dictionary:
	if button==tab:return {"ok":true,"unchanged":true}
	tab=button
	_category=0
	_selected_slot.clear()
	_reset_collection_scroll()
	return _stage()

func _tokens() -> int:
	var owner: Object=world()
	return int(owner.inventory.get(Growth96Source.item_key(Growth96Source.TOKEN),0)) if owner!=null else 0

## Every collection row of the selected tab: the original tables, then the
## 96레벨 증표 collections on 레벨 / 전체.
func _rows_of(button: String) -> Array:
	var rows: Array=[]
	if _focus_item_class_id>0:
		return _book().rows(button,_focus_item_class_id,_focus_item_uid,_focus_registration_only) if _book_ready() else rows
	if _book_ready():rows.append_array(_book().rows(button))
	if button in GROWTH96_TABS and _growth96_ready():
		for row: Dictionary in _runtime().snapshot().get("collections",[]):
			var copy: Dictionary=row.duplicate(true)
			copy["owner"]="growth96"
			rows.append(copy)
	return rows

func _spec() -> Dictionary:
	_tab_rows=_rows_of(tab)
	if _filter_data==null and _book_ready():_filter_data=FilterData.new(_book().source)
	_categories=_available_categories()
	var registered: int=0
	var required: int=0
	var complete: int=0
	for row: Dictionary in _tab_rows:
		registered+=int(row.registered)
		required+=int(row.required)
		if bool(row.complete):complete+=1
	var spec: Dictionary={}
	# Popups mount only on demand. The original trade/drop panels need their own owners.
	for absent: String in ["Trade_Popup_Purchase_Batch_Layout","Trade_Popup_Loading_Layout","ItemBook_Popup_Replace_Layout","ItemBook_Tab_Filter","ItemBook_Popup_Keypad"]:
		spec[absent]={"exclude":true}
	for absent: String in ["Nd_Info_Set/TradeInfo","Nd_Info_Set/Nd_Info_ItemDrop"]:
		spec[T+absent]={"exclude":true}
	spec["Btn_Close"]={"activate":Callable(self,"_close_requested")}
	var notices: Dictionary=tab_notices()
	for button: String in TABS:
		var on: bool=button==tab
		spec["ListView_Tab/"+button]={"visible":true,"activate":Callable(self,"_select_tab").bind(button)}
		spec["ListView_Tab/%s/On" % button]={"visible":on}
		spec["ListView_Tab/%s/Off" % button]={"visible":not on}
		# 등록 가능 red dot of a tab (TWILIGHT 근사: the tab's own authored
		# notice node under either name the client uses; none is drawn when the
		# tab has no such node).
		var dot: bool=bool(notices.get(button,false))
		for notice_node: String in TAB_NOTICE_NODES:spec["ListView_Tab/%s/%s" % [button,notice_node]]={"visible":dot}
	# Nd_Amount stays hidden as authored; 컬렉션 현황 shows the same counts.
	spec[T+"Nd_Tab"]={"visible":not _categories.is_empty()}
	spec[T+"Nd_Message"]={"visible":false}
	var search_supported: bool=Search.supports_item_book(_pack)
	spec[T+"Nd_SearchBar"]={"visible":search_supported}
	spec[T+"Nd_SearchBar/Btn_Search"]={"activate":Callable(self,"_open_search")}
	if not _query.is_empty():spec[T+"Nd_SearchBar/Btn_Search/Text"]={"role":"source_text","text":_query}
	var can_reset: bool=not _query.is_empty() or _focus_item_class_id>0 or not _effect_ids.is_empty() or _category>0
	spec[T+"Nd_SearchBar/Btn_Reset_All"]={"activate":Callable(self,"_reset_search"),"displaystate":can_reset}
	spec[T+"Nd_SearchBar/Btn_Reset_All/Normal"]={"visible":can_reset}
	spec[T+"Nd_SearchBar/Btn_Reset_All/Disabled"]={"visible":not can_reset}
	var pool: Array=filtered(_tab_rows,state,_favorites())
	if _category>0:pool=pool.filter(func(row: Dictionary) -> bool:return _category_of(row)==_category)
	if not _effect_ids.is_empty():pool=pool.filter(func(row: Dictionary) -> bool:return _filter_data.matches_effect(row,_effect_ids))
	if not _query.is_empty():pool=pool.filter(_search_matches)
	# 등록 가능한 컬렉션이 맨 위 (stable: the order above stays within each group).
	pool=registrable_first(pool,_tokens())
	_shown=pool
	_detail=_selected_item_detail()
	_effect_detail={}
	if _detail.is_empty() and not _effect_focus.is_empty() and not showing_status:
		for row: Dictionary in _shown:
			if _favorite_key(row)==_effect_focus:
				_effect_detail=_book().detail(row) if row.owner=="item_book523" else row
				break
	if _effect_detail.get("effects",[]).is_empty():_effect_detail={}
	spec[T+"Btn_Sort"]={"visible":true,"activate":Callable(self,"_cycle_state")}
	spec[T+"Btn_Sort/Text_Sort"]={"role":"source_text","text":STATES[state]}
	var filtering: bool=not _effect_ids.is_empty()
	spec[T+"Btn_Sort2"]={"visible":_effect_filter_available(),"activate":Callable(self,"_open_effect_filter")}
	spec[T+"Btn_Sort2/Normal"]={"visible":not filtering}
	spec[T+"Btn_Sort2/Enable"]={"visible":filtering}
	spec["Nd_Filter"]={"visible":filtering}
	spec["Nd_Filter/Btn_Filter"]={"activate":Callable(self,"_open_effect_filter")}
	spec["Nd_Filter/Text_Filter"]={"role":"source_text","text":_effect_filter_summary()}
	spec[T+"Nd_Collection/Text_Message"]={"role":"source_text","visible":pool.is_empty(),"text":"표시할 컬렉션이 없습니다."}
	spec[T+"Nd_Info_Set/Text_Title"]={"role":"source_text","text":"아이템 정보" if not _detail.is_empty() else (str(_effect_detail.get("name","컬렉션 효과")) if not _effect_detail.is_empty() else ("컬렉션 현황" if showing_status else "컬렉션 효과"))}
	spec[T+"Nd_Info_Set/Nd_Info_Effect"]={"visible":not showing_status and _detail.is_empty() and _effect_detail.is_empty()}
	if _effect_detail.is_empty():
		spec[T+EFFECT_DETAIL.trim_suffix("/")]={"exclude":true}
	else:
		spec[T+EFFECT_DETAIL.trim_suffix("/")]={"visible":true}
		spec[T+EFFECT_DETAIL+"Btn_Back"]={"activate":Callable(self,"_close_effect_detail")}
	spec[T+"Nd_Info_Set/Nd_Info_Condition"]={"visible":showing_status and _detail.is_empty()}
	spec.merge(_item_detail_spec())
	spec[T+"Nd_Info_Set/Nd_Info_Effect/Btn_Collection_Condition"]={"activate":Callable(self,"_toggle_status")}
	spec[T+"Nd_Info_Set/Nd_Info_Condition/Btn_Collection_Effect"]={"activate":Callable(self,"_toggle_status")}
	# The authored ListView_Effect title is the editor sample.
	spec[T+"Nd_Info_Set/Nd_Info_Effect/ListView_Effect/Text_Title"]={"visible":false}
	var condition: String=T+"Nd_Info_Set/Nd_Info_Condition/Panel_Condition/"
	for pair: Array in [["Nd_Item_Register","Text_Num",registered,required],["Nd_Item_Complete","Text_Num_0",complete,_tab_rows.size()]]:
		var base: String=condition+str(pair[0])+"/"
		var total: int=int(pair[3])
		spec[base+str(pair[1])]={"role":"source_text","text":"%d%%" % (floori(100.0*float(pair[2])/float(total)) if total>0 else 0)}
		spec[base+"Text_Num_1"]={"role":"source_text","text":str(pair[2])}
		spec[base+"Text_Num_3"]={"role":"source_text","text":str(total)}
	spec[condition+"Nd_Menu_Complete"]={"visible":false}
	return spec

func _fill(root: Node2D, out: Dictionary) -> Dictionary:
	var geometry: Dictionary=_row_geometry(ROW)
	var listed: Dictionary=_virtual_list(root,out,COLLECTION_LIST,_shown,geometry.size,_build_collection)
	if not listed.get("ok",false):return listed
	if not _categories.is_empty():
		var grades: Dictionary=_virtual_list(root,out,GRADE_LIST,_categories,Vector2(130,40),_build_category)
		if not grades.get("ok",false):return grades
	if not _detail.is_empty():
		var icon: Dictionary=_locate(root,out,INFO+"ND_ItemSlot/Slot/Sp_IconSample")
		if icon.get("ok",false) and Images.selected():
			_show_item_icon(icon.player,icon.offset,Images.describe_item_class_row(_item_row(int(_detail.option.item_class_id))))
		if _choosing_replacement:
			var replacement: Dictionary=_mount_replacement(root)
			if not replacement.get("ok",false):return replacement
	if not _effect_detail.is_empty():
		var detail_lines: Dictionary=_virtual_list(root,out,EFFECT_DETAIL_LIST,_effect_detail.effects,_row_geometry(EFFECT_ROW).size,_build_effect_detail)
		if not detail_lines.get("ok",false):return detail_lines
	elif not showing_status and _detail.is_empty():
		var lines: Dictionary=_virtual_list(root,out,EFFECT_LIST,_shown,_row_geometry(EFFECT_ROW).size,_build_effect)
		if not lines.get("ok",false):return lines
	return {"ok":true,"tab":tab,"state":STATES[state],"shown":_shown.size(),"collections":_tab_rows.size(),
		"slots":listed.slots,"slot_pictures":listed.pictures,"mounted":listed.mounted,"tokens":_tokens(),"status":showing_status}

func _category_of(row: Dictionary) -> int:
	if row.owner=="growth96":
		var raw: Dictionary=_runtime().source.collections.get(str(row.id),{}).get("raw",{})
		return _filter_data.category("Level",int(raw.get("GradeID",0)))
	return _filter_data.category(str(row.tab),int(_book().source.collection(str(row.id)).get("grade_id",0)))

func _available_categories() -> Array[Dictionary]:
	var result: Array[Dictionary]=[]
	if _filter_data==null or _pack==null or not _pack.manifest.get("scenes",{}).has(GRADES):return result
	var used: Dictionary={}
	for row: Dictionary in _tab_rows:used[_category_of(row)]=true
	for option: Dictionary in _filter_data.categories:
		if used.has(option.id):result.append(option)
	if not result.is_empty():result.push_front({"id":0,"name":"전체"})
	return result

func _select_category(id: int) -> Dictionary:
	if id==_category:return {"ok":true}
	_category=id
	_selected_slot.clear()
	_reset_collection_scroll()
	return _stage()

func _build_category(row: Dictionary, key: String) -> Dictionary:
	return _selector_pair(GRADES,"Nd_ButtonSet/Btn_All_",str(row.name),int(row.id)==_category,
		Callable(self,"_select_category").bind(int(row.id)),key)

func _selector_pair(member: String,prefix: String,label: String,selected: bool,activate: Callable,key: String) -> Dictionary:
	var spec: Dictionary={prefix+"Off":{"visible":not selected,"activate":activate},prefix+"On":{"visible":selected,"activate":activate},
		prefix+"Off/Label":{"role":"source_text","text":label},prefix+"On/Label":{"role":"source_text","text":label},
		prefix+"On/Fx_CheckBox":{"exclude":true},prefix+"On/Img_Light":{"exclude":true}}
	var out: Dictionary={}
	var bound: Dictionary=_bind(member,"",[],spec,out,key)
	var off: int=int(out["/"+prefix+"Off"].offset)
	var on: int=int(out["/"+prefix+"On"].offset)
	var scope: Array[int]=[]
	var tree: Dictionary=_read_stage_tree(member)
	_collect_subtree(Scene._node_at_offset(tree,off),scope)
	_collect_subtree(Scene._node_at_offset(tree,on),scope)
	var selected_scope: Array[int]=[]
	for offset: int in scope:
		if offset in bound.scope:selected_scope.append(offset)
	var scene:=Scene.new()
	var configured: Dictionary=scene.configure_nodes(_pack,member,selected_scope,bound.bindings)
	if not configured.get("ok",false):
		scene.free()
		return configured
	var area: Control=scene.source_nodes[off].get_meta("source_button").get("_input_area")
	var bottom: Vector2=area.global_position+Vector2(0,area.size.y)
	scene.set_meta("item_book_filter_off",off)
	scene.set_meta("item_book_filter_on",on)
	return {"ok":true,"scene":scene,"origin":Vector2(bottom.x,-bottom.y)}

func _effect_filter_available() -> bool:
	return _filter_data!=null and _pack!=null and not _filter_data.effects.is_empty() and _pack.manifest.get("scenes",{}).has(FILTER)

func _effect_filter_summary() -> String:
	var names: PackedStringArray=[]
	for id: int in _effect_ids.slice(0,4):names.append(_filter_data.name_of_effect(id))
	if _effect_ids.size()>names.size():names.append("외 %d개" % (_effect_ids.size()-names.size()))
	return ", ".join(names)

func _all_effect_ids() -> Array[int]:
	var ids: Array[int]=[]
	for entry: Dictionary in _filter_data.effects:ids.append(int(entry.id))
	return ids

func _open_effect_filter() -> Dictionary:
	if is_instance_valid(_filter_panel):return {"ok":true}
	if not is_open() or not _effect_filter_available():return _fail("source_item_book_filter_unavailable")
	_draft_effect_ids=_all_effect_ids() if _effect_ids.is_empty() else _effect_ids.duplicate()
	var spec: Dictionary={"Btn_Close":{"activate":Callable(self,"_close_effect_filter")},
		"Nd_All/Btn_On":{"activate":Callable(self,"_toggle_all_effects")},
		"Nd_All/Btn_Off":{"activate":Callable(self,"_toggle_all_effects")},
		"Nd_All/Btn_On/Fx_CheckBox":{"exclude":true},
		"Btn_Apply":{"activate":Callable(self,"_apply_effect_filter")},
		"Btn_Save":{"activate":Callable(self,"_save_effect_filter")},
		"Btn_Back":{"activate":Callable(self,"_load_effect_filter")},
		"ListView":{"input":Callable(self,"_list_input").bind(KEY_FILTER)}}
	var out: Dictionary={}
	var bound: Dictionary=_bind(FILTER,"",[],spec,out)
	bound.bindings[FILTER_ROOT]={"visible":true}
	var panel:=Scene.new()
	var opened: Dictionary=panel.configure_project(_pack,ROOT,FILTER_PROJECT,bound.bindings,bound.scope)
	if opened.get("ok",false):opened=panel.activate_authored_component_opacity()
	if not opened.get("ok",false):
		panel.free()
		return opened
	var listed: Dictionary=_virtual_list(panel,out,"ListView",_filter_data.effects,Vector2(176,48),_build_effect_choice,3,KEY_FILTER)
	if not listed.get("ok",false):
		panel.free()
		return listed
	_filter_panel=panel
	_filter_nodes=out
	panel.z_index=1
	_scene.add_child(panel)
	_update_effect_filter()
	return {"ok":true}

func _build_effect_choice(row: Dictionary,key: String) -> Dictionary:
	var id: int=int(row.id)
	var pair: Dictionary=_selector_pair(FILTER,FILTER_CHECKBOX+"Btn_",str(row.name),id in _draft_effect_ids,
		Callable(self,"_toggle_effect").bind(id),key)
	if pair.get("ok",false):pair.scene.set_meta("item_book_effect_id",id)
	return pair

func _update_effect_filter() -> void:
	if not is_instance_valid(_filter_panel):return
	var all: bool=_draft_effect_ids.size()==_filter_data.effects.size()
	_filter_panel.source_nodes[_filter_nodes["/Nd_All/Btn_On"].offset].visible=all
	_filter_panel.source_nodes[_filter_nodes["/Nd_All/Btn_Off"].offset].visible=not all
	var apply_enabled: bool=not _draft_effect_ids.is_empty()
	_filter_panel.source_nodes[_filter_nodes["/Btn_Apply"].offset].get_meta("source_button").set_source_state("normal" if apply_enabled else "disabled")
	_filter_panel.source_nodes[_filter_nodes["/Btn_Apply/Normal"].offset].visible=apply_enabled
	_filter_panel.source_nodes[_filter_nodes["/Btn_Apply/Disabled"].offset].visible=not apply_enabled
	for scene: Node2D in _scrolls.get(KEY_FILTER,{}).get("mounted",{}).values():
		var selected: bool=int(scene.get_meta("item_book_effect_id")) in _draft_effect_ids
		scene.source_nodes[scene.get_meta("item_book_filter_on")].visible=selected
		scene.source_nodes[scene.get_meta("item_book_filter_off")].visible=not selected

func _toggle_all_effects() -> Dictionary:
	if _draft_effect_ids.size()==_filter_data.effects.size():_draft_effect_ids.clear()
	else:_draft_effect_ids=_all_effect_ids()
	_update_effect_filter()
	return {"ok":true}

func _toggle_effect(id: int) -> Dictionary:
	if id in _draft_effect_ids:_draft_effect_ids.erase(id)
	else:_draft_effect_ids.append(id)
	_update_effect_filter()
	return {"ok":true}

func _close_effect_filter() -> Dictionary:
	if is_instance_valid(_filter_panel):
		_filter_panel.hide()
		_filter_panel.queue_free()
	_filter_panel=null
	_filter_nodes.clear()
	_scrolls.erase(KEY_FILTER)
	_draft_effect_ids.clear()
	return {"ok":true}

func _apply_effect_filter() -> Dictionary:
	if _draft_effect_ids.is_empty():return {"ok":false}
	_effect_ids.clear()
	if _draft_effect_ids.size()!=_filter_data.effects.size():_effect_ids.assign(_draft_effect_ids)
	_close_effect_filter()
	_selected_slot.clear()
	_reset_collection_scroll()
	return _stage()

func _save_effect_filter() -> Dictionary:
	var owner: Object=world()
	if owner==null or _draft_effect_ids.is_empty():return {"ok":false}
	owner.ui_preferences[EFFECTS_KEY]=_draft_effect_ids.duplicate()
	owner._request_deferred_save()
	return {"ok":true}

func _load_effect_filter() -> Dictionary:
	var owner: Object=world()
	var saved: Variant=owner.ui_preferences.get(EFFECTS_KEY) if owner!=null else null
	if not saved is Array:return {"ok":false}
	var selected: Dictionary={}
	for value: Variant in saved:
		if value is int or (value is float and is_finite(value) and value==floorf(value)):
			selected[int(value)]=true
	var ids: Array[int]=[]
	for id: int in _all_effect_ids():
		if selected.has(id):ids.append(id)
	if ids.is_empty():return {"ok":false}
	_draft_effect_ids=ids
	_update_effect_filter()
	return {"ok":true}

func _build_collection(row: Dictionary,key: String) -> Dictionary:
	var view: Dictionary=_book().detail(row) if row.owner=="item_book523" else row
	var out: Dictionary={}
	var built: Dictionary=_scene_of(ROW,_collection_row(view).spec,out,key)
	if not built.get("ok",false):return built
	built.scene.set_meta(ROW_LIST_META,key)
	var slots: Dictionary=_fill_slots(built.scene,out,view)
	if not slots.get("ok",false):
		built.scene.free()
		return slots
	built.merge(slots)
	built["origin"]=_row_geometry(ROW).origin
	return built

func _build_effect(row: Dictionary,key: String) -> Dictionary:
	var view: Dictionary=_book().detail(row) if row.owner=="item_book523" else row
	var out: Dictionary={}
	var built: Dictionary=_scene_of(EFFECT_ROW,_effect_row(view).spec,out,key)
	if built.get("ok",false) and not view.get("effects",[]).is_empty():
		var located: Dictionary=_locate(built.scene,out,"Panel_Effect")
		if located.get("ok",false):
			var host: Node2D=located.player.source_nodes.get(located.offset)
			var origin: Node2D=host.get_node_or_null("SourceContentOrigin") if host!=null else null
			if origin!=null:
				# Input only over the authored touch-enabled panel. The
				# original row renders its own textures and states.
				var button:=EffectRowInput.new()
				button.bind_activation(Callable(self,"_effect_pressed").bind(_favorite_key(row)),_node_size(out,"Panel_Effect"),true)
				button.set_meta(Router.DRAG_META,Callable(self,"_list_input").bind(key))
				origin.add_child(button)
				host.set_meta("source_button",button)
	built["origin"]=_row_geometry(EFFECT_ROW).origin
	return built

func _build_effect_detail(effect: Dictionary,key: String) -> Dictionary:
	var spec: Dictionary={"Panel_Effect/Label_Title":{"role":"source_text","text":str(effect.get("display",""))},
		"Panel_Effect/ListView_Effect":{"exclude":true}}
	var built: Dictionary=_scene_of(EFFECT_ROW,spec,{},key)
	built["origin"]=_row_geometry(EFFECT_ROW).origin
	return built

func _effect_pressed(row_id: String) -> Dictionary:
	if _dragged() or not is_open() or showing_status or not _detail.is_empty():
		return {"ok":true,"ignored":true}
	if not _shown.any(func(row: Dictionary)->bool:return _favorite_key(row)==row_id):
		return _fail("source_item_book_collection_changed")
	_effect_focus=row_id
	return _stage()

func _close_effect_detail() -> Dictionary:
	_effect_focus=""
	return _stage()

## Indices cover one row of overscan on each side of the authored view.
static func _list_span(count: int,scroll: float,height: float,pitch: float) -> Vector2i:
	return Vector2i(maxi(0,floori(-scroll/pitch)-1),mini(count,ceili((-scroll+height)/pitch)+1))

func _virtual_list(root: Node2D,out: Dictionary,suffix: String,rows: Array,extent: Vector2,build: Callable,columns: int=1,scroll_key: String="") -> Dictionary:
	var list: Dictionary=_list(root,out,suffix)
	if not list.get("ok",false):return list
	var key: String=list.key if scroll_key.is_empty() else scroll_key
	var size: Vector2=list.size
	var gap: float=float(_node_options(out,suffix).get("itemMargin",0))
	var pitch: float=extent.y+gap
	if pitch<=0.0 or size.y<=0.0:return _fail("source_item_book_list_geometry_invalid")
	var count: int=ceili(float(rows.size())/float(columns))
	var view: Dictionary={"content":list.content,"value":0.0,"min":minf(0.0,size.y-count*pitch+gap),
		"size":size,"rows":rows,"extent":extent,"pitch":pitch,"columns":columns,"count":count,
		"build":build,"mounted":{},"span":Vector2i(-1,-1),"held_line":-1}
	var result: Dictionary=_mount_list_rows(key,view,0.0)
	if result.get("ok",false):_scrolls[key]=view
	return result

func _mount_list_rows(key: String,view: Dictionary,at: float) -> Dictionary:
	var span: Vector2i=_list_span(view.count,at,view.size.y,view.pitch)
	if span==view.span and not view.get("prune",false):return {"ok":true}
	var entries: Array=view.rows
	var columns: int=view.columns
	var size: Vector2=view.size
	var extent: Vector2=view.extent
	var mounted: Dictionary=view.mounted
	var ready: Dictionary={}
	var slots: int=0
	var pictures: int=0
	for i: int in range(span.x*columns,mini(span.y*columns,entries.size())):
		if mounted.has(i):continue
		var row: Dictionary=view.build.call(entries[i],key)
		if not row.get("ok",false):
			for pending: Dictionary in ready.values():pending.scene.free()
			return row
		ready[i]=row
		slots+=int(row.get("slots",0))
		pictures+=int(row.get("pictures",0))
	for i: int in mounted.keys():
		var line: int=i/columns
		if (line>=span.x and line<span.y) or line==view.held_line:continue
		var previous: Node2D=mounted[i]
		mounted.erase(i)
		if previous.has_meta("item_book_cards_scroll"):_scrolls.erase(previous.get_meta("item_book_cards_scroll"))
		previous.hide()
		previous.queue_free()
	for i: int in ready:
		var row: Dictionary=ready[i]
		var position: Vector2=Vector2((size.x/columns-extent.x)*0.5+float(i%columns)*size.x/columns,
			size.y-extent.y-view.pitch*float(i/columns))
		_place(view.content,row.scene,{"origin":row.origin},position)
		row.scene.set_meta(ROW_LIST_META,key)
		_forward_row_drags(row.scene,key)
		mounted[i]=row.scene
	view.span=span
	view.prune=false
	return {"ok":true,"slots":slots,"pictures":pictures,"mounted":mounted.size()}

func _scroll_to(key: String,value: float) -> void:
	var view: Dictionary=_scrolls.get(key,{})
	if view.has("mounted") and is_instance_valid(view.content):
		if not _mount_list_rows(key,view,clampf(value,float(view.min),0.0)).get("ok",false):return
	super._scroll_to(key,value)

func _list_input(event: InputEvent,key: String) -> void:
	var view: Dictionary=_scrolls.get(key,{})
	if event is InputEventScreenTouch and view.has("mounted") and is_instance_valid(view.content):
		if event.pressed:
			var local: Vector2=view.content.get_global_transform_with_canvas().affine_inverse()*event.position
			view.held_line=floori((local.y+float(view.size.y))/float(view.pitch))
		else:
			view.held_line=-1
			view.prune=true
			_mount_list_rows(key,view,view.value)
	super._list_input(event,key)

func _selected_item_detail() -> Dictionary:
	if _selected_slot.size()!=2:return {}
	var book: Object=_book()
	for row: Dictionary in _shown:
		if str(row.id)!=_selected_slot[0] or row.get("owner")!="item_book523":continue
		for card: Dictionary in row.cards:
			if str(card.id)!=_selected_slot[1]:continue
			var focus: Dictionary={}
			if _focus_item_class_id>0:focus={"item_class_id":_focus_item_class_id,"uid":_focus_item_uid}
			var alternatives: Array=[]
			for requirement: Dictionary in book.source.registration(str(row.id)).get("cards",[]):
				if str(requirement.id)==str(card.id):
					alternatives=requirement.items
					break
			var option: Dictionary=card
			if _choosing_replacement:
				for candidate: Dictionary in alternatives:
					if int(candidate.get("book_item_id",0))!=_replacement_id:continue
					option=candidate
					focus["book_item_id"]=_replacement_id
					break
			var offer: Dictionary=book.quote(str(row.id),str(card.id),focus) if not card.registered else {}
			return {"collection":str(row.id),"card":str(card.id),"option":offer.get("option",option),"alternatives":alternatives,
				"focus":focus,"offer":offer,"registered":card.registered,"progress":int(card.get("progress",0))}
	return {}

func _item_detail_spec() -> Dictionary:
	if _detail.is_empty():return {INFO.trim_suffix("/") : {"exclude":true}}
	var detail: Dictionary=_detail
	var option: Dictionary=detail.option
	var id: int=int(option.item_class_id)
	var record: Dictionary=ItemInfo.record_of(world(),id)
	var stats: Array=Tooltip.stat_rows(record)
	var stat_text: PackedStringArray=[]
	for row: Array in stats:stat_text.append("%s %s" % [str(row[0]),str(row[1])])
	var about: String=Tooltip.description(id) if stat_text.is_empty() else ", ".join(stat_text)
	var requirements: String=item_requirement_text(option)
	# A description too long for the authored box (던전 증표: 약탈한 황금 ...)
	# failed the whole detail; the brief detail keeps the requirement alone.
	if _detail_brief:about=""
	if not requirements.is_empty():
		about=requirements if about.is_empty() else about+"\n"+requirements
	var can_register: bool=detail.offer.get("ok",false)
	# 일부 등록: the registered count so far over the required amount; a card in
	# progress keeps its started alternative (no replacement).
	var progress: int=int(detail.get("progress",0))
	var shows_amount: bool=detail.registered or progress>0
	var amount_text: String="%d/%d" % [int(option.amount) if detail.registered else progress,int(option.amount)]
	var can_replace: bool=not detail.registered and progress==0 and _focus_item_uid.is_empty() and detail.alternatives.size()>1 \
		and _pack.manifest.get("scenes",{}).has(REPLACE)
	var spec: Dictionary={INFO.trim_suffix("/") : {"visible":true},
		INFO+"Text_1":{"visible":false},INFO+"Img_Title":{"visible":false},
		INFO+"Btn_Tooltip_Close":{"activate":Callable(self,"_close_item_detail")},
		INFO+"ND_ItemSlot/Label_Title":{"role":"source_text","text":_book().source.option_label(option)},
		INFO+"ListView_BasicInfo/Panel_set/Text_Title":{"role":"source_text","text":"설명","visible":not about.is_empty()},
		INFO+"ListView_BasicInfo/Panel_set/Text_Desc":{"role":"source_text","text":about,"visible":not about.is_empty()},
		INFO+"ND_ItemSlot/Nd_Amount":{"visible":false},
		INFO+"ND_ItemSlot/Nd_Amount_Registration":{"visible":shows_amount},
		INFO+"ND_ItemSlot/Nd_Amount_Registration/Label_Amount":{"role":"source_text","text":amount_text},
		INFO+"ND_ItemSlot/Label_Info":{"visible":not shows_amount},
		INFO+"Btn_Replace":{"visible":can_replace,"activate":Callable(self,"_open_replacement")},
		INFO+"Btn_Register":{"visible":not detail.registered,"displaystate":can_register,"activate":Callable(self,"_register_item_detail")},
		INFO+"Btn_Register/Normal":{"visible":can_register},INFO+"Btn_Register/Disabled":{"visible":not can_register}}
	spec[INFO+"Enchant_Info"]={"exclude":true}
	var show_trade: bool=not detail.registered and supports_local_offer(option) and _trade_members_available()
	# 서버 / 월드 거래소 choice: one local market, so the pair is not drawn.
	spec[INFO+"Nd_Btn_Trade"]={"exclude":true}
	# The 거래소 checkbox (CheckBox_Trade) replaces the hidden Btn_Trade at
	# the same place; its 시세 panel has the 거래소 바로 가기.
	spec[INFO+"Btn_Trade"]={"exclude":true}
	_market_spec(spec,id,int(option.get("book_item_id",0)),show_trade)
	var drop_button: String=INFO+"ND_ItemSlot/Btn_ItemDrop"
	var craft_button: String=INFO+"ND_ItemSlot/Btn_Production"
	var sources_available: bool=AcquisitionPopup.supported(_pack) and Acquisition.available()
	if sources_available:
		var crafts_available: bool=not Acquisition.connected_crafts(id,world().crafting.recipes,true).is_empty()
		spec[drop_button]={"visible":true,"activate":Callable(self,"_open_item_sources").bind(id,false)}
		spec[craft_button]={"visible":true,"displaystate":crafts_available,"activate":Callable(self,"_open_item_sources").bind(id,true)}
		spec[craft_button+"/Normal"]={"visible":crafts_available}
		spec[craft_button+"/Disabled"]={"visible":not crafts_available}
	else:
		spec[drop_button]={"exclude":true}
		spec[craft_button]={"exclude":true}
	for leaf: String in UNUSED_SLOT_NODES:spec[INFO+"ND_ItemSlot/Slot/"+leaf]={"exclude":true}
	return spec

## 거래소 시세 (Node_MarketPrice): the local market's reference unit price
## (평균) and today's offers (최고 / 최저, 판매 중 N건) for the item, from
## trade523_market (the 거래소 window's runtime); 거래소 바로 가기 opens that
## window on the item when the requirement can be bought (+0 일반).
func _market_spec(spec: Dictionary, id: int, book_item_id: int, show_trade: bool) -> void:
	var market: Object=_market() if id>0 and _trade_members_available() else null
	var M: String=INFO+"Node_MarketPrice/"
	spec[INFO+"CheckBox_Trade"]={"visible":market!=null,"role":"checkbox","selected":market_open,"activate":Callable(self,"_toggle_market")}
	var shown: bool=market!=null and market_open
	spec[M.trim_suffix("/")]={"visible":shown}
	if not shown:return
	var reference: Dictionary=market.price_reference(id)
	var offers: Array=market.listings(id)
	var high: float=-1.0
	var low: float=-1.0
	for offer: Variant in offers:
		var unit: float=float((offer as Dictionary).get("unit_price",0.0))
		high=maxf(high,unit)
		low=unit if low<0.0 else minf(low,unit)
	var rows: Dictionary={"Nd_Avg":float(reference.get("unit",-1.0)) if not reference.is_empty() else -1.0,"Nd_High":high,"Nd_Low":low}
	for row: String in rows:
		var value: float=rows[row]
		spec[M+"ListView_PriceInfo/Panel_Set/"+row+"/Text_Volume"]={"role":"source_text","text":TradeWindow._unit(value) if value>=0.0 else "-"}
	spec[M+"ListView_PriceInfo/Panel_Set/Text_1_0_0_0"]={"role":"source_text","text":TradeWindow._price_basis(str(reference.get("basis",""))) if not reference.is_empty() else "시세 자료 없음"}
	spec[M+"ListView_PriceInfo/Panel_Set/Text_1_0_1"]={"role":"source_text","text":"오늘 판매 중 %d건" % offers.size()}
	spec[M+"Exchange_On"]={"visible":show_trade}
	spec[M+"Exchange_On/Button"]={"activate":Callable(self,"_open_item_trade").bind(id,book_item_id)}
	spec[M+"Exchange_Off"]={"visible":not show_trade}
	spec[M+"Exchange_Off/Button"]={"activate":Callable(self,"_trade_unavailable")}

func _market() -> Object:
	if _market_runtime!=null:return _market_runtime
	var owner: Object=world()
	if owner==null or owner.get("source_shop")==null:return null
	var runtime: RefCounted=TradeWindow.Market.new()
	if not runtime.configure(owner).get("ok",false):return null
	_market_runtime=runtime
	return runtime

func _toggle_market(_checked: Variant=null) -> Dictionary:
	if _dragged():return {"ok":true,"ignored_after_drag":true}
	market_open=not market_open
	return _stage()

func _trade_unavailable() -> Dictionary:
	var registered: bool=not _detail.is_empty() and bool(_detail.registered)
	_message("이미 등록한 아이템입니다" if registered else "거래소에서는 +0 일반 아이템만 구매할 수 있어 이 등록 조건은 바로 갈 수 없습니다")
	return {"ok":false,"code":"source_item_book_trade_condition"}

## Offline Trade.buy only grants normal +0, so no offer shortcut can present
## an enhanced/blessed requirement as satisfied by a different variant.
static func supports_local_offer(option: Dictionary) -> bool:
	return int(option.get("item_class_id",0))>0 and int(option.get("enchant",-1))==0 and int(option.get("bless",-1))==1

static func item_requirement_text(option: Dictionary) -> String:
	if int(option.get("item_class_id",0))<=0:return ""
	var kind: Dictionary={1:"일반",2:"축복",3:"저주"}
	return "등록 조건: +%d · %s · %d개" % [int(option.get("enchant",0)),str(kind.get(int(option.get("bless",0)),"원본 조건")),int(option.get("amount",1))]

func _trade_members_available() -> bool:
	var owner: Object=world()
	if _pack==null or owner==null or owner.get("source_shop")==null:return false
	var scenes: Dictionary=_pack.manifest.get("scenes",{})
	return TradeWindow.REQUIRED_MEMBERS.all(func(member: String)->bool:return scenes.has(member))

func _open_item_trade(id: int, book_item_id: int) -> Dictionary:
	if _dragged():return {"ok":true,"ignored_after_drag":true}
	if _detail.is_empty() or _detail.registered or _choosing_replacement:return _fail("source_item_book_selection_changed")
	var option: Dictionary=_detail.option
	if int(option.item_class_id)!=id or int(option.get("book_item_id",0))!=book_item_id or not supports_local_offer(option):
		return _fail("source_item_book_selection_changed")
	var owner: Object=hud()
	var controller: Variant=owner.get("original_main_ui_controller") if owner!=null else null
	if not _trade_members_available() or not is_instance_valid(controller) or not controller.has_method("try_open_overlay_window") or not controller.has_method("close_feature_windows"):
		return _fail("source_item_book_trade_unavailable")
	# Do not dismiss the chosen collection until the new scene is mounted.
	var inspected: Dictionary=controller.try_open_overlay_window("trade",["search",id])
	if inspected.get("ok",false):controller.close_feature_windows("trade")
	else:_message("원본 거래소 화면을 열 수 없습니다.")
	return inspected

func _open_item_sources(id: int, crafts_only: bool) -> Dictionary:
	if _detail.is_empty() or int(_detail.option.item_class_id)!=id or _choosing_replacement:
		return _fail("source_item_book_selection_changed")
	var name_value: String=_book().source.item_name(id)
	var opened: Dictionary
	if crafts_only:
		var links: Array[Dictionary]=Acquisition.connected_crafts(id,world().crafting.recipes,true)
		if links.is_empty():
			_message("현재 열 수 있는 제작식이 없습니다.")
			return _fail("source_item_book_crafts_unavailable")
		opened=hud().open_item_acquisition523(id,name_value,"",links)
	else:
		opened=hud().open_item_acquisition523(id,name_value)
	if not opened.get("handled",false):
		_message("제작식 목록을 열 수 없습니다." if crafts_only else "원본 획득처를 열 수 없습니다.")
	return opened

func _open_replacement() -> Dictionary:
	if _detail.is_empty() or _detail.registered or _detail.alternatives.size()<2 or not _focus_item_uid.is_empty():return {"ok":false}
	_choosing_replacement=true
	_replacement_id=int(_detail.option.get("book_item_id",_detail.alternatives[0].book_item_id))
	var mounted: Dictionary=_stage()
	if mounted.get("ok",false):return mounted
	_close_replacement()
	_message("원본 대체 아이템 선택창을 열 수 없습니다.")
	return mounted

func _close_replacement() -> Dictionary:
	_choosing_replacement=false
	_replacement_id=0
	return _stage()

func _select_replacement(id: int) -> Dictionary:
	if _dragged() or not _choosing_replacement:return {"ok":false}
	_replacement_id=id
	return _stage()

func _mount_replacement(root: Node2D) -> Dictionary:
	var ready: bool=_detail.offer.get("ok",false) and _detail.focus.get("book_item_id",0)==_replacement_id
	var spec: Dictionary={"Btn_Close":{"activate":Callable(self,"_close_replacement")},
		"Btn_Cancel":{"activate":Callable(self,"_close_replacement")},
		"Btn_Registration":{"activate":Callable(self,"_register_item_detail"),"displaystate":ready},
		"Btn_Registration/Normal":{"visible":ready},"Btn_Registration/Disabled":{"visible":not ready},
		"Btn_Registration/Normal/Fx_Btn_Activation":{"exclude":true},
		"Fx_Popup_LeftUp":{"exclude":true},"Fx_Popup_RightBottom":{"exclude":true}}
	var out: Dictionary={}
	var bound: Dictionary=_bind(REPLACE,"",[],spec,out)
	bound.bindings[REPLACE_ROOT]={"visible":true}
	var panel:=Scene.new()
	var opened: Dictionary=panel.configure_project(_pack,ROOT,REPLACE_PROJECT,bound.bindings,bound.scope)
	if opened.get("ok",false):opened=panel.activate_authored_component_opacity()
	if not opened.get("ok",false):panel.free();return opened
	root.add_child(panel)
	var rows: Array=[]
	for option: Dictionary in _detail.alternatives:
		var id: int=int(option.book_item_id)
		var chosen: bool=id==_replacement_id
		var slot: Dictionary=slot_spec(false,chosen and ready,false,int(option.amount),Callable(self,"_select_replacement").bind(id))
		slot["Panel/Text_ItemName"]={"role":"source_text","text":_book().source.option_label(option),"visible":true}
		slot["CommonSlot/Sp_Select"]={"visible":chosen}
		rows.append({"member":SLOT,"spec":slot})
	var placed: Dictionary=_fill_list(panel,out,"ListView",rows)
	if not placed.get("ok",false):return placed
	for index: int in placed.scenes.size():
		_item_picture(placed.scenes[index],placed.outs[index],_item_row(int(_detail.alternatives[index].item_class_id)))
	return {"ok":true}

static func _effect_text(row: Dictionary) -> String:
	var names: PackedStringArray=[]
	for effect: Variant in row.get("effects",[]):
		if effect is Dictionary:names.append(str(effect.get("display","")))
	return ", ".join(names)

## The row's one-line option: the first effect and how many more (the
## effect panel lists them all).
static func _effect_summary(row: Dictionary) -> String:
	var effects: Array=row.get("effects",[])
	if effects.size()<=2:return _effect_text(row)
	return "%s 외 %d" % [str(effects[0].get("display","")),effects.size()-1]

func _collection_row(row: Dictionary) -> Dictionary:
	var done: bool=bool(row.complete)
	var recommend: bool=bool(row.get("recommend",false)) and not done
	var can_register: bool=registrable(row,_tokens() if str(row.get("owner",""))=="growth96" else 0)
	var notice_available: bool=_pack!=null and _pack.manifest.get("atlases",{}).get(NOTICE_ATLAS,{}).get("frames",{}).has("Icn_Slot_New.png")
	var key: String=_favorite_key(row)
	var bookmarked: bool=_favorites().get(key,false)==true
	var spec: Dictionary={"Panel_Itembook/Bg":{"visible":not done and not recommend},"Panel_Itembook/Bg_Complete":{"visible":done},
		"Panel_Itembook/Bg_Recommend":{"visible":recommend},"Panel_Itembook/Bg_Recommend_01":{"exclude":true},
		"Panel_Itembook/Fx_Select":{"exclude":true},"Panel_Itembook/Icon_New":{"exclude":true},
		"Panel_Itembook/Icn_BookMark/BookMark_Off":{"visible":not bookmarked,"activate":Callable(self,"_toggle_favorite").bind(key)},
		"Panel_Itembook/Icn_BookMark/BookMark_On":{"visible":bookmarked,"activate":Callable(self,"_toggle_favorite").bind(key)},
		"ListView_Title/Label_Title":{"role":"source_text","text":"%s (%d/%d)" % [str(row.name),int(row.registered),int(row.required)]},
		"Panel_Badge/Image_Complete":{"visible":done},"Panel_Badge/Image_Recommend":{"visible":recommend},"Panel_Badge/Image_Recommend_01":{"exclude":true},
		"ListView_Title/Label_Lv":{"visible":false},
		"ListView_Option/Label_Option":{"role":"source_text","text":_effect_summary(row)}}
	var owner: Object = hud()
	var unread: bool = owner!=null and owner.has_method("collection_row_unseen") and owner.collection_row_unseen("item",str(row.id))
	if (can_register or unread) and notice_available:spec["Panel_Itembook/Icon_New"]={"visible":true}
	return {"member":ROW,"spec":spec}

## One card's ItemBook_Slot: Item_Own when registered, Item_Possible when the
## bag holds it, the amount above 1, and no name (the original keeps
## Text_ItemName hidden: the slot is the icon alone). A card with a 일부 등록
## shows its progress as "등록/필요" in the amount text.
static func slot_spec(registered: bool, possible: bool, growth: bool, amount: int, press: Callable, progress: int=0) -> Dictionary:
	var amount_text: String="%s/%s" % [_number(progress),_number(amount)] if not registered and progress>0 and amount>1 else _number(amount)
	var spec: Dictionary={"Panel/Item_Own":{"visible":registered},"Panel/Item_Possible":{"visible":possible},
		"Panel/Text_ItemName":{"exclude":true},
		"Panel/Text_Amount":{"visible":not growth and amount>1,"role":"source_text","text":amount_text},
		"Panel/Fx_Registration":{"exclude":true},"CommonSlot/Btn":{"activate":press,"displaystate":press.is_valid()}}
	# 사용자 목록 8: the Common_Slot layers a collection slot never shows (all
	# hidden as authored) are not built; a page of 40-50 slots built each one
	# with its sprites, materials and back buffers (~10 ms a slot).
	for name: String in UNUSED_SLOT_NODES:spec["CommonSlot/"+name]={"exclude":true}
	return spec

## One ItemBook_Slot per card (growth96: per token requirement).
func _fill_slots(scene: Node2D, out: Dictionary, row: Dictionary) -> Dictionary:
	var growth: bool=str(row.get("owner",""))=="growth96"
	var tokens: int=_tokens() if growth else 0
	var specs: Array=[]
	for card: Dictionary in row.get("cards",[]):
		var registered: bool=bool(card.registered)
		var possible: bool=not registered and (tokens>0 if growth else bool(card.get("possible",false)))
		var amount: int=int(card.get("amount",1))
		var press: Callable=Callable(self,"_slot_pressed").bind(str(card.id),registered) if growth else Callable(self,"_card_pressed").bind(str(row.id),str(card.id),registered,int(card.item_class_id))
		if not card.get("focus_match",true):press=Callable()
		specs.append({"member":SLOT,"spec":slot_spec(registered,possible,growth,amount,press,0 if growth else int(card.get("progress",0)))})
	var key: String=_card_scroll_key(row)
	var placed: Dictionary=_fill_list(scene,out,"Panel_Itembook/CardListView",specs,NAN,true,1,key)
	if not placed.get("ok",false):return placed
	scene.set_meta("item_book_cards_scroll",key)
	var pictures: int=0
	var cards: Array=row.get("cards",[])
	var dimmed: int=0
	for index: int in range((placed.scenes as Array).size()):
		var raw: Dictionary=_growth_item_row(str(cards[index].id)) if growth else _item_row(int(cards[index].get("item_class_id",0)))
		if not _item_picture(placed.scenes[index],placed.outs[index],raw):continue
		pictures+=1
		# Not yet registered: the icon in gray, softly blurred (shader only).
		if not bool(cards[index].registered) and _dim_picture(placed.scenes[index],placed.outs[index]):dimmed+=1
	return {"ok":true,"slots":specs.size(),"pictures":pictures,"dimmed":dimmed}

func _card_scroll_key(row: Dictionary) -> String:
	return "/ItemBookCards/"+_favorite_key(row)

## The slot icon of an unregistered card: gray + soft blur material
## (source_material.gray_blur, TWILIGHT 근사 of the client's gray UI shader).
func _dim_picture(scene: Node2D, out: Dictionary) -> bool:
	var located: Dictionary=_locate(scene,out,"CommonSlot/Sp_IconSample")
	if not located.get("ok",false):return false
	var node: Variant=located.player.source_nodes.get(located.offset)
	var sprite: Variant=node.get_meta("source_sprite") if is_instance_valid(node) and node.has_meta("source_sprite") else null
	if not sprite is Sprite2D or (sprite as Sprite2D).texture==null:return false
	var material: ShaderMaterial=SourceMaterial.gray_blur((sprite as Sprite2D).texture)
	if material==null:return false
	(sprite as Sprite2D).material=material
	return true

func _growth_item_row(card_id: String) -> Dictionary:
	var runtime: Object=_runtime()
	if runtime==null:return {}
	var requirement: Dictionary=runtime.source.cards.get(card_id,{}).get("item",{})
	return runtime.source.items.get(str(int(requirement.get("ItemClassID",0))),{})

func _item_row(item_class_id: int) -> Dictionary:
	var book: Object=_book()
	if book==null or item_class_id<=0 or book.source.reader==null:return {}
	return book.source.reader.row("ItemClass",item_class_id)

## The card item's own original icon (its original ItemClass row).
func _item_picture(scene: Node2D, out: Dictionary, row: Dictionary) -> bool:
	var located: Dictionary=_locate(scene,out,"CommonSlot/Sp_IconSample")
	if not located.get("ok",false) or row.is_empty() or not Images.selected():return false
	var info: Dictionary=Images.describe_item_class_row(row)
	info["role"]="item_book_registration_item"
	return _show_item_icon(located.player, located.offset, info)

func _effect_row(row: Dictionary) -> Dictionary:
	var spec: Dictionary={"Panel_Effect/Label_Title":{"role":"source_text","text":"%s (%d/%d)" % [str(row.name),int(row.registered),int(row.required)]},
		"Panel_set/Label_Effect01":{"role":"source_text","text":_effect_text(row)}}
	return {"member":EFFECT_ROW,"spec":spec}

func _toggle_status() -> Dictionary:
	_effect_focus=""
	showing_status=not showing_status
	return _stage()

## An original ItemBook card: item_book523 quote -> confirmation -> execute.
func _card_pressed(collection_id: String, card_id: String, registered: bool, item_class_id: int) -> Dictionary:
	if _dragged():return {"ok":true,"ignored_after_drag":true}
	var owner: Object = hud()
	if owner!=null and owner.has_method("acknowledge_collection_row"): owner.acknowledge_collection_row("item",collection_id)
	_effect_focus=""
	_selected_slot.assign([collection_id,card_id])
	_detail_brief=false
	var showing: Dictionary=_stage()
	if showing.get("ok",false):return showing
	_detail_brief=true
	showing=_stage()
	if showing.get("ok",false):return showing
	_detail_brief=false
	# Older configured packs can omit the authored detail's textures.
	_selected_slot.clear()
	_stage()
	if registered:return ItemInfo.toggle(hud(),item_class_id)
	return _register_card(collection_id,card_id,item_class_id)

func _close_item_detail() -> Dictionary:
	_selected_slot.clear()
	_choosing_replacement=false
	return _stage()

func _register_item_detail() -> Dictionary:
	if _detail.is_empty() or _detail.registered:return {"ok":false}
	if _choosing_replacement and _detail.focus.get("book_item_id",0)!=_replacement_id:return {"ok":false}
	return _register_card(str(_detail.collection),str(_detail.card),int(_detail.option.item_class_id),_detail.offer,int(_detail.focus.get("book_item_id",0)))

func _register_card(collection_id: String, card_id: String, item_class_id: int, last_offer: Dictionary={}, option_id: int=0) -> Dictionary:
	var book: Object=_book()
	if book==null:return _fail("source_item_book_runtime_unavailable")
	var focus: Dictionary={}
	if _focus_item_class_id>0:focus={"item_class_id":_focus_item_class_id,"uid":_focus_item_uid}
	if option_id>0:focus["book_item_id"]=option_id
	var offer: Dictionary=book.quote(collection_id,card_id,focus)
	if not offer.get("ok",false):
		_message(str(offer.get("message","등록할 수 없습니다")))
		if offer.get("code")=="missing":
			var details: Dictionary=ItemInfo.toggle(hud(),item_class_id)
			if details.get("ok",false):return details
		return {"ok":false,"code":"item_book_register_refused","reason":str(offer.get("code",""))}
	if not last_offer.is_empty() and offer!=last_offer:
		_message("등록 재료가 변경되었습니다. 다시 확인하세요.")
		return _stage()
	var revision: int=int(offer.revision)
	focus["offer"]=offer.duplicate(true)
	var review: Control=hud().confirm_item_collection_registration("컬렉션 등록",str(offer.get("message","")),func(_count: int=1) -> void:
		var result: Dictionary=book.execute(collection_id,card_id,revision,focus)
		_message(str(result.get("message","")))
		if result.get("ok",false):_choosing_replacement=false
		if is_open():_stage())
	if review==null:
		_message("원본 컬렉션 등록 확인창을 열 수 없습니다.")
		return _fail("source_item_book_registration_review_unavailable")
	return {"ok":true,"existing_confirmation":true,"collection":collection_id,"card":card_id}

## A 96레벨 증표 slot: the existing growth96 quote -> confirmation -> execute.
func _slot_pressed(id: String, registered: bool) -> Dictionary:
	if _dragged():return {"ok":true,"ignored_after_drag":true}
	if registered:
		_message("이미 등록한 증표입니다")
		return {"ok":true,"registered":true}
	var runtime: Object=_runtime()
	var offer: Dictionary=runtime.quote("register",id)
	if not offer.get("ok",false):
		_message(str(offer.get("message",offer.get("error","등록할 수 없습니다"))))
		return {"ok":false,"code":"item_book_register_refused"}
	var revision: int=int(offer.revision)
	var review: Control=hud().confirm_item_collection_registration("증표 등록",str(offer.get("message","")),func(_count: int=1) -> void:
		var result: Dictionary=runtime.execute("register",id,revision)
		_message(str(result.get("message",result.get("error",""))))
		if is_open():_stage())
	if review==null:
		_message("원본 증표 등록 확인창을 열 수 없습니다.")
		return _fail("source_item_book_registration_review_unavailable")
	return {"ok":true,"existing_confirmation":true,"id":id}
