extends "res://scripts/ui/original_ui/source_main_change_page.gd"
## The original 523 card collection window: Change_WinTotal with its
## Change_CollectionView page. Collections are the existing
## world.card_collections rows (scripts/cards/collection_runtime.gd): each
## is one original Change_List_Collection row (name, 완성 mark, effect text,
## the member cards as Change_Card_A_<grade> with their own pictures). The
## grade sidebar is Change_WinTotal_Class, the effect totals
## Change_List_Collection_Text (현재 | 최대), and 컬렉션 현황 shows the
## acquisition and completion counts. Completion stays automatic in the
## runtime (first acquisition, no card consumed); nothing is registered here.
## 검색: the original ItemBook_Popup_Keypad from Change_CollectionView.
## The previous inline editor is kept for packs without the keypad.
## 효과 opens the shared 523 filter at its Change_CollectionView anchor.
## Older packs keep the single-effect cycle. 초기화 clears both filters.
## 즐겨찾기 (Icn_BookMark): a tap marks or unmarks the collection (saved per
## category in world.ui_preferences.card_collection_bookmarks523); marked
## collections are listed first. The 현황 circles (Graph_Register /
## Graph_Complete) show their rate as a radial fill of the original ring
## (source_radial_fill, as the mastery window).
const Rules=preload("res://scripts/cards/native_collection_rules.gd")
const SourceUI=preload("res://scripts/ui/source_collection_presentation.gd")
const ROW="UI/Change/Change_List_Collection.csb"
const EFFECT_ROW="UI/Change/Change_List_Collection_Text.csb"
const P="Change_CollectionView/"
const STATES: Array[String]=["전체","진행 중","완성","미완성","즐겨찾기"]
const COLLECTION_LIST: String=P+"Nd_Collection/ListView_Button"
const MEMBER_LIST: String="Panel_Collection/CardListView"
const ROW_OVERSCAN: int=1
const RadialFill=preload("res://scripts/ui/original_ui/source_radial_fill.gd")
const BOOKMARK_KEY: String="card_collection_bookmarks523"
## 현황 circle suffix -> 0..1 rate (set by _spec, drawn by _fill).
var _graphs: Dictionary={}
var focus: String=""
var grade: String="전체"
var state: int=0
var showing_status: bool=false
var query: String=""
const EffectPicker=preload("res://scripts/ui/original_ui/source_card_effect_picker.gd")
var _picker: RefCounted
var effect_keys: Array[String]=[]
var effect_key: String:
	get:return "" if effect_keys.is_empty() else effect_keys[0]
	set(value):
		effect_keys.clear()
		if not value.is_empty():effect_keys.append(value)
const Search=preload("res://scripts/ui/original_ui/source_main_inventory_search.gd")
var _keypad: RefCounted
var _search_editor: LineEdit
var _rows: Array=[]
var _filtered_rows: Array=[]
## Collection id -> completed, as the list was ordered with (_listed_done).
var _done: Dictionary={}
var _records: Dictionary={}
var _seen_new_rows: Dictionary={}

func required_members() -> Array[String]:
	return [WIN_TOTAL,ROW,EFFECT_ROW,GRADE_ROW]

func _page() -> String:
	return "Change_CollectionView"

func _tab() -> String:
	return "collection"

func open(parent: Node, category_name: String, identity: String="") -> Dictionary:
	if not Cards.CATEGORIES.has(category_name):return _fail("source_card_collection_category_unsupported")
	if category_name!=category:
		grade="전체"
		state=0
		query=""
		effect_key=""
	category=category_name
	_reset_collection_scroll()
	focus=identity
	_done.clear()
	_records.clear()
	return open_window(parent)

func _runtime() -> Object:
	var owner: Object=world()
	return owner.get("card_collections") if owner!=null else null

# A permanently owned card starts an awakening collection, even when the
# rules still report zero met slots. Never grant completion or its effects.
func _started(row: Dictionary) -> bool:
	if int(row.get("met_count",0))>0:return true
	for member: Dictionary in row.get("requirements",[]):
		if member.get("awakened",false) and _owned(str(member.id),str(member.category)):return true
	return false

func _filtered() -> Array:
	var result: Array=[]
	for row: Dictionary in _rows:
		if grade!="전체" and str(row.get("grade",""))!=grade:continue
		var done: bool=bool(row.get("completed",false))
		if state==1 and (done or not _started(row)):continue
		if state==2 and not done:continue
		if state==3 and done:continue
		if not effect_key.is_empty() and not _has_effect(row,effect_keys):continue
		if not query.is_empty() and not _matches(row,query):continue
		result.append(row)
	# The completed ones last (user request 2027-01-01), 즐겨찾기 first among
	# the others and among them, each group in its own order.
	var marked: Array[String]=bookmarks()
	var groups: Array[Array]=[[],[],[],[]]
	for row: Dictionary in result:
		var liked: bool=marked.has(str(row.get("id","")))
		if state==4 and not liked:continue
		groups[(2 if _listed_done(row) else 0)+(0 if liked else 1)].append(row)
	return groups[0]+groups[1]+groups[2]+groups[3]

## Completed when the window opened or the grade was chosen: a collection that
## completes meanwhile stays where it is.
func _listed_done(row: Dictionary) -> bool:
	if _done.is_empty():
		for each: Dictionary in _rows:_done[str(each.get("id",""))]=bool(each.get("completed",false))
	return _done.get_or_add(str(row.get("id","")),bool(row.get("completed",false)))

## The category's bookmarked collection ids.
func bookmarks() -> Array[String]:
	var result: Array[String]=[]
	var owner: Object=world()
	var prefs: Variant=owner.get("ui_preferences") if owner!=null else null
	var stored: Variant=prefs.get(BOOKMARK_KEY,{}) if prefs is Dictionary else {}
	var ids: Variant=stored.get(category,[]) if stored is Dictionary else []
	if ids is Array:
		for id: Variant in ids:result.append(str(id))
	return result

func _toggle_bookmark(identity: String) -> Dictionary:
	if _dragged():return {"ok":true,"ignored_after_drag":true}
	var owner: Object=world()
	var prefs: Variant=owner.get("ui_preferences") if owner!=null else null
	if not prefs is Dictionary or identity.is_empty():return _fail("source_collection_bookmark_unavailable")
	var stored: Dictionary=prefs.get(BOOKMARK_KEY,{}) if prefs.get(BOOKMARK_KEY,{}) is Dictionary else {}
	var ids: Array[String]=bookmarks()
	var marked: bool=not ids.has(identity)
	if marked:ids.append(identity)
	else:ids.erase(identity)
	stored[category]=Array(ids)
	prefs[BOOKMARK_KEY]=stored
	if owner.has_method("_request_deferred_save"):owner.call("_request_deferred_save")
	_message("즐겨찾기에 등록했습니다" if marked else "즐겨찾기를 해제했습니다")
	_stage()
	return {"ok":true,"id":identity,"bookmarked":marked}

func _spec() -> Dictionary:
	var runtime: Object=_runtime()
	_rows=runtime.snapshot(category,focus) if runtime!=null else []
	_filtered_rows=_filtered()
	var spec: Dictionary=_frame_spec()
	spec[P+"ItemBook_Tab_Filter"]={"exclude":true}
	spec[P+"ItemBook_Popup_Keypad"]={"exclude":true}
	spec[P+"Nd_Collection/Text_Message"]={"visible":_filtered_rows.is_empty()}
	spec[P+"Btn_Sort"]={"activate":Callable(self,"_cycle_state")}
	spec[P+"Btn_Sort/Text_Sort"]={"role":"source_text","text":STATES[state]}
	var effect_title: String=_effect_title(effect_key) if effect_keys.size()<=1 else "효과 %d개" % effect_keys.size()
	spec[P+"Btn_Sort2"]={"activate":Callable(self,"_effect_filter")}
	spec[P+"Btn_Sort2/Normal"]={"visible":effect_key.is_empty()}
	spec[P+"Btn_Sort2/Enable"]={"visible":not effect_key.is_empty()}
	spec[P+"Btn_Sort2/Enable/Text_Sort"]={"role":"source_text","text":effect_title}
	spec[P+"Nd_SearchBar/Btn_Search"]={"activate":Callable(self,"_search")}
	if not query.is_empty():spec[P+"Nd_SearchBar/Btn_Search/Text"]={"role":"source_text","text":query}
	var filtering: bool=grade!="전체" or state!=0 or not focus.is_empty() or not query.is_empty() or not effect_key.is_empty()
	spec[P+"Nd_SearchBar/Btn_Reset_All"]={"activate":Callable(self,"_reset"),"displaystate":filtering}
	spec[P+"Nd_SearchBar/Btn_Reset_All/Normal"]={"visible":filtering}
	spec[P+"Nd_SearchBar/Btn_Reset_All/Disabled"]={"visible":not filtering}
	spec[P+"Nd_Info_Set/Nd_Info_Effect"]={"visible":not showing_status}
	spec[P+"Nd_Info_Set/Nd_Info_Condition"]={"visible":showing_status}
	spec[P+"Nd_Info_Set/Text_Title"]={"role":"source_text","text":"컬렉션 현황" if showing_status else "컬렉션 효과"}
	spec[P+"Nd_Info_Set/Nd_Info_Effect/Btn_Collection_Condition"]={"activate":Callable(self,"_toggle_status")}
	spec[P+"Nd_Info_Set/Nd_Info_Condition/Btn_Collection_Effect"]={"activate":Callable(self,"_toggle_status")}
	# The authored ListView_Effect row is the editor sample; effect rows are
	# original Change_List_Collection_Text scenes.
	spec[P+"Nd_Info_Set/Nd_Info_Effect/ListView_Effect/Panel_set"]={"visible":false}
	var acquired: int=0
	var owner: Object=hud()
	var records: Array=owner.get("catalog_data").get(category,[]) if owner!=null else []
	for record: Variant in records:
		if record is Dictionary and _owned(Cards.card_id(record)):acquired+=1
	var completed: int=0
	for row: Dictionary in _rows:
		if bool(row.get("completed",false)):completed+=1
	for pair: Array in [["Nd_Item_Register",acquired,records.size(),"Text_Num"],["Nd_Item_Complete",completed,_rows.size(),"Text_Num_0"]]:
		var base: String=P+"Nd_Info_Set/Nd_Info_Condition/Panel_Condition/"+str(pair[0])+"/"
		var total: int=int(pair[2])
		spec[base+str(pair[3])]={"role":"source_text","text":"%d%%" % (floori(100.0*float(pair[1])/float(total)) if total>0 else 0)}
		spec[base+"Text_Num_1"]={"role":"source_text","text":str(pair[1])}
		spec[base+"Text_Num_3"]={"role":"source_text","text":str(total)}
		var graph: String=base+("Graph_Register" if pair[0]=="Nd_Item_Register" else "Graph_Complete")
		spec[graph]={"visible":true}
		_graphs[graph]=float(pair[1])/float(total) if total>0 else 0.0
	return spec

func _fill(root: Node2D, out: Dictionary) -> Dictionary:
	# Grade sidebar.
	var sidebar: Array=[]
	for current: String in SIDEBAR:
		var count: int=0
		var done: int=0
		for row: Dictionary in _rows:
			if current=="전체" or str(row.get("grade",""))==current:
				count+=1
				if bool(row.get("completed",false)):done+=1
		sidebar.append(_grade_row(current,"( %d / %d )" % [done,count],current==grade,Callable(self,"_select_grade").bind(current)))
	var grades: Dictionary=_optional(_fill_list(root,out,P+"Nd_Tab/ListView_Class",sidebar))
	if not grades.get("ok",false):return grades
	# Collection rows.
	var listed: Dictionary=_optional(_mount_collection_rows(root,out))
	if not listed.get("ok",false):return listed
	# Effect totals: current (completed) | possible (every available row).
	var effects: Array=_effect_rows()
	var lines: Dictionary=_optional(_fill_list(root,out,P+"Nd_Info_Set/Nd_Info_Effect/ListView_Effect",effects))
	if not lines.get("ok",false):return lines
	var graphs: int=0
	for graph: String in _graphs:
		var located: Dictionary=_locate(root,out,graph)
		var node: Variant=located.player.source_nodes.get(located.offset) if located.get("ok",false) else null
		var sprite: Variant=node.get_meta("source_sprite") if is_instance_valid(node) and node.has_meta("source_sprite") else null
		if sprite is Sprite2D and RadialFill.apply(sprite,float(_graphs[graph])):graphs+=1
	return {"ok":true,"category":category,"collections":_rows.size(),"shown":int(listed.rows),"built_rows":int(listed.get("built_rows",0)),"cards":int(listed.get("cards",0)),"card_pictures":int(listed.get("pictures",0)),"effects":effects.size(),"graphs":graphs,"grade":grade,"state":STATES[state],"status":showing_status}

func _mount_collection_rows(root: Node2D, out: Dictionary) -> Dictionary:
	var list: Dictionary=_list(root,out,COLLECTION_LIST)
	if not list.get("ok",false):return list
	var geometry: Dictionary=_row_geometry(ROW)
	var gap: float=float(_node_options(out,COLLECTION_LIST).get("itemMargin",0))
	var height: float=geometry.size.y
	var pitch: float=height+gap
	if height<=0.0 or pitch<=0.0:return _fail("source_collection_row_geometry_invalid")
	var key: String=list.key
	var used: float=0.0 if _filtered_rows.is_empty() else float(_filtered_rows.size()-1)*pitch+height
	_scrolls[key]={"content":list.content,"min":minf(0.0,list.size.y-used),"value":0.0,
		"collection_rows":_filtered_rows,"built":{},"size":list.size,"geometry":geometry,"pitch":pitch}
	var synced: Dictionary=_sync_collection_rows(key)
	if not synced.get("ok",false):return synced
	var built: Dictionary=_scrolls[key].built
	var cards: int=0
	var pictures: int=0
	for row: Dictionary in built.values():
		cards+=int(row.cards)
		pictures+=int(row.pictures)
	return {"ok":true,"rows":_filtered_rows.size(),"built_rows":built.size(),"cards":cards,"pictures":pictures}

func _sync_collection_rows(key: String) -> Dictionary:
	var list: Dictionary=_scrolls[key]
	var rows: Array=list.collection_rows
	var size: Vector2=list.size
	var geometry: Dictionary=list.geometry
	var extent: Vector2=geometry.size
	var pitch: float=list.pitch
	var top: float=-float(list.value)
	var first: int=maxi(0,floori(top/pitch)-ROW_OVERSCAN)
	var end: int=mini(rows.size(),ceili((top+size.y)/pitch)+ROW_OVERSCAN)
	var built: Dictionary=list.built
	for index: int in built.keys():
		if (index>=first and index<end) or index==int(list.get("drag_row",-1)):continue
		_scrolls.erase(built[index].member_key)
		built[index].scene.hide()
		built[index].scene.queue_free()
		built.erase(index)
	for index: int in range(first,end):
		if built.has(index):continue
		var member_key: String="%s/members/%d" % [key,index]
		var row_out: Dictionary={}
		var made: Dictionary=_scene_of(ROW,_collection_row(rows[index]),row_out,key)
		if not made.get("ok",false):return made
		var row_scene: Node2D=made.scene
		row_scene.set_meta(ROW_LIST_META,key)
		var placed: Dictionary=_fill_cards(row_scene,row_out,rows[index],member_key)
		if not placed.get("ok",false):
			row_scene.free()
			return placed
		_forward_row_drags(row_scene,key)
		_keep_row_during_drag(row_scene,key,index)
		_place(list.content,row_scene,geometry,Vector2((size.x-extent.x)*0.5,size.y-extent.y-float(index)*pitch))
		built[index]={"scene":row_scene,"member_key":member_key,"cards":placed.cards,"pictures":placed.pictures}
	var owner: Object=hud()
	if owner!=null and owner.has_method("collection_row_unseen"):
		# Include the clipped viewport, excluding the rows built ahead of it.
		for index: int in range(maxi(first,floori(top/pitch)),mini(end,ceili((top+size.y)/pitch))):
			var row: Dictionary=rows[index]
			if float(index)*pitch+extent.y<=top or not built.has(index) or not row.get("completed",false):continue
			var identity: String=str(row.get("id",""))
			if not identity.is_empty() and owner.collection_row_unseen("card",identity):_seen_new_rows[identity]=true
	return {"ok":true}

## The native router owns a touch by its original button. Keep at most that
## one clipped row until release so crossing the viewport cannot end a swipe.
func _keep_row_during_drag(node: Node, key: String, index: int) -> void:
	for meta: String in ["source_button","source_checkbox"]:
		if not node.has_meta(meta):continue
		var button: Object=node.get_meta(meta)
		if not is_instance_valid(button):continue
		var forward: Variant=button.get_meta(Router.DRAG_META,Callable())
		if forward is Callable and forward.is_valid():
			button.set_meta(Router.DRAG_META,Callable(self,"_collection_row_drag").bind(key,index,forward))
	for child: Node in node.get_children():_keep_row_during_drag(child,key,index)

func _collection_row_drag(event: InputEvent, key: String, index: int, forward: Callable) -> void:
	var list: Dictionary=_scrolls.get(key,{})
	if list.is_empty():return
	if event is InputEventScreenTouch and event.pressed and not event.canceled:
		list.drag_row=index
	forward.call(event)
	if event is InputEventScreenTouch and (not event.pressed or event.canceled):
		list.erase("drag_row")
		_scrolled(key)

func _scrolled(key: String) -> void:
	if not _scrolls.get(key,{}).has("collection_rows"):
		super._scrolled(key)
		return
	var previous: Variant=_stage_trees
	if previous==null:_stage_trees={}
	var result: Dictionary=_sync_collection_rows(key)
	_stage_trees=previous
	if not result.get("ok",false):last_result=result

func _reset_collection_scroll() -> void:
	for list: Dictionary in _scrolls.values():
		if not list.has("collection_rows"):continue
		list.value=0.0
		for row: Dictionary in list.built.values():
			_scrolls.erase(row.member_key)

func _collection_row(row: Dictionary) -> Dictionary:
	var done: bool=bool(row.get("completed",false))
	var title: String="%s (%d/%d)" % [str(row.get("name","")),int(row.get("met_count",0)),(row.get("requirements",[]) as Array).size()]
	var effects: PackedStringArray=[]
	for effect: Variant in row.get("effects",[]):
		if effect is Dictionary:effects.append(SourceUI.interval_description(effect))
	var owner: Object=hud()
	var identity: String = str(row.get("id",""))
	var marked: bool=bookmarks().has(identity)
	var unread: bool = done and not identity.is_empty() and owner!=null and owner.has_method("collection_row_unseen") and owner.collection_row_unseen("card",identity)
	var spec: Dictionary={"Panel_Include_Collection":{"exclude":true},
		"Panel_Collection/Bg":{"visible":not done},"Panel_Collection/Bg_Complete":{"visible":done},
		"Panel_Collection/Fx_Select":{"visible":false},"Panel_Collection/Icon_New":{"visible":unread},
		"Icn_BookMark/BookMark_On":{"visible":marked,"activate":Callable(self,"_toggle_bookmark").bind(identity)},
		"Icn_BookMark/BookMark_Off":{"visible":not marked,"activate":Callable(self,"_toggle_bookmark").bind(identity)},
		"ListView_Title/Label_Title":{"role":"source_text","text":title},
		"ListView_Title/Image_Complete":{"visible":done},
		"ListView_Option/Label_Option":{"role":"source_text","text":", ".join(effects)}}
	return spec

## Member cards of one collection row in its CardListView.
func _fill_cards(scene: Node2D, out: Dictionary, row: Dictionary, member_key: String) -> Dictionary:
	var lookup: Dictionary=_lookup()
	var cards: Array=[]
	var records: Array[Dictionary]=[]
	var owned: Array[bool]=[]
	for requirement: Variant in row.get("requirements",[]):
		if not requirement is Dictionary:continue
		var record: Dictionary=lookup.get(str(requirement.get("category",category))+":"+str(requirement.get("id","")),{})
		if record.is_empty():continue
		# An IsAwaken member (BuffCardCollection.IsAwaken: the awakened card
		# is required) keeps the awakened look, so it is told apart from the
		# plain card of the same name.
		var card: Dictionary=_card_row(record,false,Callable(self,"_card_pressed").bind(_member_label(requirement)),bool(requirement.get("awakened",false)))
		if card.is_empty():continue
		cards.append(card)
		records.append(record)
		owned.append(bool(requirement.get("met",false)))
	var placed: Dictionary=_fill_list(scene,out,MEMBER_LIST,cards,NAN,true,1,member_key)
	if not placed.get("ok",false):return placed
	var pictures: int=0
	var awakened: int=0
	var marks: int=0
	for index: int in range(cards.size()):
		if _card_picture(placed.scenes[index],placed.outs[index],records[index]):pictures+=1
		if bool(cards[index].get("awakened",false)):
			awakened+=1
			if _card_awaken_mark(placed.scenes[index],cards[index]):marks+=1
		# Unowned members keep the game's existing unowned tint.
		if not owned[index]:placed.scenes[index].modulate=preload("res://scripts/ui/catalog_card_ownership.gd").UNOWNED_ICON_TINT
	return {"ok":true,"cards":cards.size(),"pictures":pictures,"awakened":awakened,"awaken_marks":marks}

## The tap message of a member card: its name, its own deck (a 마법인형
## collection also lists 변신 cards, and 41 names exist in both decks) and
## whether the collection needs it awakened.
func _member_label(requirement: Dictionary) -> String:
	var name: String=str(requirement.get("name",""))
	if name.is_empty():return ""
	var deck: String=str(requirement.get("category",category))
	return "%s · %s%s" % [name,deck," · 각성 카드" if bool(requirement.get("awakened",false)) else ""]

## category:card id -> catalog record (built once per open).
func _lookup() -> Dictionary:
	if not _records.is_empty():return _records
	var owner: Object=hud()
	for member_category: String in Cards.CATEGORIES:
		for record: Variant in owner.get("catalog_data").get(member_category,[]):
			if record is Dictionary:_records[member_category+":"+Cards.card_id(record)]=record
	return _records

func _effect_rows() -> Array:
	var runtime: Object=_runtime()
	var active: Dictionary={}
	var possible: Dictionary={}
	var labels: Dictionary={}
	var units: Dictionary={}
	var order: Array[String]=[]
	if runtime==null:return []
	for row: Dictionary in _rows:
		if not bool(row.get("available",true)):continue
		for effect: Dictionary in runtime.displayed_effects(row,true):
			var key: String=SourceUI.effect_identity(effect)
			if not possible.has(key):order.append(key)
			possible[key]=float(possible.get(key,0))+float(effect.value)
			labels[key]=SourceUI.effect_title(effect)
			units[key]=str(effect.get("unit",""))
		if bool(row.get("completed",false)):
			for effect: Dictionary in runtime.displayed_effects(row):
				var key: String=SourceUI.effect_identity(effect)
				active[key]=float(active.get(key,0))+float(effect.value)
	var rows: Array=[]
	for key: String in order:
		var unit: String="%" if units[key]=="percent" else ""
		var on: bool=float(active.get(key,0))!=0.0
		var spec: Dictionary={"Nd_Effect/On":{"visible":on},"Nd_Effect/Off":{"visible":not on}}
		for state_name: String in ["On","Off"]:
			spec["Nd_Effect/%s/Label_Dsc" % state_name]={"role":"source_text","text":str(labels[key])}
			spec["Nd_Effect/%s/Label_Num01" % state_name]={"role":"source_text","text":_value(float(active.get(key,0)))+unit}
			spec["Nd_Effect/%s/Label_Num02" % state_name]={"role":"source_text","text":_value(float(possible[key]))+unit}
		rows.append({"member":EFFECT_ROW,"spec":spec})
	return rows

static func _value(value: float) -> String:
	return ("+" if value>0 else "")+(str(int(value)) if value==floorf(value) else String.num(value,2))

func _select_grade(value: String) -> Dictionary:
	if _dragged():return {"ok":true,"ignored_after_drag":true}
	grade=value
	_done.clear()
	_reset_collection_scroll()
	return _stage()

func _cycle_state() -> Dictionary:
	state=(state+1)%STATES.size()
	_reset_collection_scroll()
	return _stage()

func _toggle_status() -> Dictionary:
	showing_status=not showing_status
	return _stage()

func _reset() -> Dictionary:
	grade="전체"
	state=0
	focus=""
	query=""
	effect_key=""
	_reset_collection_scroll()
	if is_instance_valid(_search_editor):_search_editor.text=""
	var owner: Object=hud()
	if owner!=null and owner.get("normal_card_collection_focus")!=null:owner.set("normal_card_collection_focus","")
	return _stage()

func search_is_open() -> bool:
	return _keypad!=null and _keypad.is_open()

func search_presentation() -> Dictionary:
	return _keypad.presentation() if search_is_open() else {}

func focus_search_at(point: Vector2) -> bool:
	return search_is_open() and _keypad.focus_input_at(point)

func _close_keypad() -> void:
	if _keypad!=null:_keypad.close()
	_keypad=null

func _submit_query(_value: String) -> void:
	if search_is_open():_keypad.apply_query()

func apply_search_query(value: String) -> Dictionary:
	if not is_open() or not search_is_open():return _fail("source_collection_search_closed")
	_close_keypad()
	return set_query(value)

## Commit once, on 검색 or the keyboard submit. Cancel discards draft text.
func _search() -> Dictionary:
	if search_is_open():return {"ok":true}
	var editor: LineEdit=_editor()
	if editor==null:return _fail("source_collection_search_host_unavailable")
	editor.text=query
	if Search.supports_collection(_pack):
		_keypad=Search.new()
		var configured: Dictionary=_keypad.configure_collection(_pack,self,editor)
		var opened: Dictionary=_keypad.open(_parent.get_ref()) if configured.get("ok",false) else configured
		if not opened.get("ok",false):_close_keypad()
		return opened
	editor.grab_focus()
	editor.edit()
	return {"ok":true,"editing":true}

func _editor() -> LineEdit:
	if is_instance_valid(_search_editor):return _search_editor
	var parent: Object=_parent.get_ref() if _parent!=null else null
	if not parent is Node:return null
	var editor: LineEdit=preload("res://scripts/ui/native_touch_line_edit.gd").new()
	editor.name="CollectionSearchInput"
	editor.max_length=24
	if Search.supports_collection(_pack):
		editor.hide()
		editor.text_submitted.connect(_submit_query)
	else:
		# The original bar draws the text; the editor only takes the keyboard.
		editor.self_modulate=Color(1,1,1,0)
		editor.size=Vector2(1,1)
		editor.position=Vector2(-8,-8)
		editor.text_changed.connect(set_query)
		editor.text_submitted.connect(func(_text: String) -> void: editor.release_focus())
	(parent as Node).add_child(editor)
	_search_editor=editor
	return editor

func set_query(value: String) -> Dictionary:
	query=value.strip_edges()
	_reset_collection_scroll()
	return _stage() if is_open() else {"ok":true,"query":query}

func close() -> void:
	if _picker!=null:_picker.close()
	_picker=null
	_close_keypad()
	var owner: Object=hud()
	if owner!=null and owner.has_method("acknowledge_collection_row"):
		for identity: String in _seen_new_rows: owner.acknowledge_collection_row("card",identity)
	_seen_new_rows.clear()
	if is_instance_valid(_search_editor):
		_search_editor.release_focus()
		_search_editor.queue_free()
	_search_editor=null
	super.close()
	# 16 MB of rows; opening and every change read them anew (_spec).
	_rows=[]
	_filtered_rows=[]

func _apply_effects(selected: Array[String]) -> Dictionary:
	if not is_open():return _fail("source_collection_closed")
	effect_keys.assign(selected)
	_reset_collection_scroll()
	return _stage()

## A label for each distinct displayed effect, only when opening the picker.
## Use the same target-specific identity as the existing collection results.
func _effect_filter() -> Dictionary:
	var labels: Dictionary=_effect_labels()
	var choices: Array[String]=[]
	choices.assign(labels.keys())
	if choices.is_empty():
		effect_key=""
		_reset_collection_scroll()
		_message("효과로 고를 컬렉션이 없습니다")
		return _stage() if is_open() else {"ok":true}
	if is_open() and EffectPicker.supports(_pack):
		if _picker!=null and _picker.is_open():return {"ok":true}
		var page: Dictionary=_locate(_scene,_out,P+"Btn_Sort2")
		if not page.get("ok",false):return page
		_picker=EffectPicker.new()
		var ready: Dictionary=_picker.configure(_pack,hud())
		if not ready.get("ok",false):return ready
		return _picker.open(page.player,category,labels,effect_keys,_apply_effects)
	var at: int=choices.find(effect_key)
	effect_key=choices[at+1] if at+1<choices.size() else ""
	_reset_collection_scroll()
	_message("효과: "+_effect_title(effect_key))
	return _stage() if is_open() else {"ok":true,"effect":effect_key}

## Effect identities of the listed collections, in first-seen order.
func effect_choices() -> Array[String]:
	var result: Array[String]=[]
	result.assign(_effect_labels().keys())
	return result

func _effect_labels() -> Dictionary:
	var found: Dictionary={}
	var runtime: Object=_runtime()
	for row: Dictionary in _rows:
		for effect: Variant in (runtime.displayed_effects(row,true) if runtime!=null else row.get("effects",[])):
			if not effect is Dictionary:continue
			var key: String=SourceUI.effect_identity(effect)
			if not found.has(key):found[key]=SourceUI.effect_title(effect)
	return found

func _has_effect(row: Dictionary, keys: Array[String]) -> bool:
	var runtime: Object=_runtime()
	for effect: Variant in (runtime.displayed_effects(row,true) if runtime!=null else row.get("effects",[])):
		if effect is Dictionary and SourceUI.effect_identity(effect) in keys:return true
	return false

func _effect_title(key: String) -> String:
	if key.is_empty():return "모든 효과"
	var runtime: Object=_runtime()
	for row: Dictionary in _rows:
		for effect: Variant in (runtime.displayed_effects(row,true) if runtime!=null else row.get("effects",[])):
			if effect is Dictionary and SourceUI.effect_identity(effect)==key:return SourceUI.effect_title(effect)
	return "모든 효과"

## A collection matches by its name or a member card's name.
static func _matches(row: Dictionary, text: String) -> bool:
	var needle: String=text.to_lower()
	if str(row.get("name","")).to_lower().contains(needle):return true
	for requirement: Variant in row.get("requirements",[]):
		if requirement is Dictionary and str(requirement.get("name","")).to_lower().contains(needle):return true
	return false

func _card_pressed(_checked: bool, name: String) -> Dictionary:
	if _dragged():return {"ok":true,"ignored_after_drag":true}
	if not name.is_empty():_message(name)
	return {"ok":true}
