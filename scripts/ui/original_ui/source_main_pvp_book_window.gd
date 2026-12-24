extends "res://scripts/ui/original_ui/source_main_window_kit.gd"
## The original 523 PvP 도감 window (PVPBookScene / PVPBook_All) over the
## TWILIGHT AI users (world.ai_users): the targets of the player's PvP are
## AI users (user decision 2026-12-10).
## - PVP 기록 tab (PVPBook_Tab_Record): one PVPBook_List_Record per recorded
##   kill of / death to an AI user, newest first (time in Korea time, 처치 or
##   사망, the AI user's name and clan). 전체 / 처치 / 사망 filter the list.
## - 복수 요청 tab (PVPBook_Tab_Revenge): one PVPBook_List_Revenge per AI user
##   that killed the player within the last 12 hours, with the death time.
##   Btn_Revenge asks, then world.ai_users.revenge takes the original price
##   (10 / 20 / 30 diamonds, 3 times) and brings the two together.
## Left out (online only or no original rule here): PVP 랭킹 (server
## ranking; PVPRank only names rank buffs), PVP 메시지 설정, 조롱, the
## opponent / message popups, the 도움 (assist) filter, class and clan
## emblem pictures (no AI user class/emblem art mapping).
const ROOT="UI/PVPBookScene.csb"
const RECORD_ROW="UI/PVPBook/PVPBook_List_Record.csb"
const REVENGE_ROW="UI/PVPBook/PVPBook_List_Revenge.csb"
const A="PVPBook_All_Layout/"
const STATE=preload("res://scripts/ai_users/ai_user_state.gd")
var tab: String="record"
## record filter: all / kill / death.
var filter: String="all"
var _records: Array=[]
var _revenge: Array=[]

func required_members() -> Array[String]:
	return [ROOT,"UI/PVPBook/PVPBook_All.csb","UI/PVPBook/PVPBook_Tab_Record.csb","UI/PVPBook/PVPBook_Tab_Revenge.csb",RECORD_ROW,REVENGE_ROW]

func _root_member() -> String:
	return ROOT

## PVPBookScene is laid out on the 1200x675 design frame.
func _root_position() -> Vector2:
	return Vector2.ZERO

func _state() -> Object:
	var owner: Object=world()
	var service: Variant=owner.get("ai_users") if owner!=null else null
	return service.get("state") if service is Object else null

func _read() -> Dictionary:
	var state: Object=_state()
	if state==null or not state.has_method("pvp_records"):return _fail("source_pvp_book_window_ai_users_unavailable")
	_records=state.pvp_records()
	_revenge=state.revenge_targets()
	return {"ok":true}

func open(parent: Node) -> Dictionary:
	var read: Dictionary=_read()
	if not read.get("ok",false):return read
	tab="record"
	filter="all"
	if not is_open():_cache.remember(_pack)
	return open_window(parent)

## Closing returns what the window added to the shared UI caches.
var _cache=preload("res://scripts/ui/original_ui/source_window_cache_floor.gd").new()
var last_release: Dictionary={}
func close() -> void:
	var was_open: bool=is_open()
	super.close()
	if was_open:last_release=_cache.release(_pack)

func shown_records() -> Array:
	return _records if filter=="all" else _records.filter(func(entry: Dictionary) -> bool: return str(entry.kind)==filter)

## --- Spec -----------------------------------------------------------------------

func _spec() -> Dictionary:
	var spec: Dictionary={}
	for name: String in ["Black_BG","Black_BG_0","PVPBook_Popup_Ranking_Layout","PVPBook_Popup_OpponentInfo_Layout","PVPBook_Popup_MessageBox_Layout","PVPBook_Popup_MessageOption_Layout"]:spec[name]={"exclude":true}
	spec[A+"Nd_FullScreenBG/Img_bg1"]={"role":"consume"}
	spec[A+"Nd_TopMenu/Btn_Close"]={"activate":Callable(self,"_close_requested")}
	var record: bool=tab=="record"
	spec[A+"Nd_TabMenu/Btn_Summary_On"]={"visible":record}
	spec[A+"Nd_TabMenu/Btn_Summary_Off"]={"visible":not record,"activate":Callable(self,"_tab").bind("record")}
	spec[A+"Nd_TabMenu/Btn_PvpHelp_On"]={"visible":not record}
	spec[A+"Nd_TabMenu/Btn_PvpHelp_Off"]={"visible":record,"activate":Callable(self,"_tab").bind("revenge")}
	spec[A+"Nd_TabMenu/Sprite_New1"]={"visible":false}
	for name: String in ["Btn_Message","Nd_PVPRanking","PVPBook_List_Ranking","Label_Time","Btn_HelpBox"]:spec[A+name]={"exclude":true}
	spec[A+"PVPBook_Tab_Record"]={"visible":record} if record else {"exclude":true}
	spec[A+"PVPBook_Tab_Revenge"]={"visible":not record} if not record else {"exclude":true}
	if record:
		var r: String=A+"PVPBook_Tab_Record/"
		spec[r+"Nd_PVPRecord/Nd_Notice"]={"visible":shown_records().is_empty()}
		for pair: Array in [["All","all"],["Kill","kill"],["Death","death"]]:
			spec[r+"CheckBox_Menu/Btn_%s_On" % pair[0]]={"visible":filter==pair[1]}
			spec[r+"CheckBox_Menu/Btn_%s_Off" % pair[0]]={"visible":filter!=pair[1],"activate":Callable(self,"_filter").bind(pair[1])}
		for name: String in ["Btn_Help_On","Btn_Help_Off","Image_1_1"]:spec[r+"CheckBox_Menu/"+name]={"exclude":true}
	else:
		var v: String=A+"PVPBook_Tab_Revenge/Nd_RevengeList/"
		spec[v+"Nd_Notice"]={"visible":_revenge.is_empty()}
		spec[v+"Btn_Sort"]={"exclude":true}
	return spec

## --- Fill -----------------------------------------------------------------------

static func _clan_name(clan: String) -> String:
	if clan==STATE.PLAYER_CLAN:return "우리 혈맹"
	var record: Dictionary=STATE.clan_record(clan)
	return str(record.get("name","-")) if not record.is_empty() else "-"

static func _time(at: int) -> String:
	if at<=0:return "-"
	var date: Dictionary=Time.get_datetime_dict_from_unix_time(at+9*3600)
	return "%02d-%02d-%02d   %02d:%02d" % [int(date.year)%100,date.month,date.day,date.hour,date.minute]

func _fill(root: Node2D, out: Dictionary) -> Dictionary:
	if tab=="record":
		var rows: Array=shown_records()
		if rows.is_empty():return {"ok":true,"tab":tab,"rows":0}
		var listed: Dictionary=_virtual_list(root,out,A+"PVPBook_Tab_Record/Nd_PVPRecord/Nd_ListView/ListView",rows,_row_geometry(RECORD_ROW).size,_build_record)
		if not listed.get("ok",false):return listed
		return {"ok":true,"tab":tab,"filter":filter,"rows":rows.size(),"mounted":int(listed.get("mounted",0))}
	if _revenge.is_empty():return {"ok":true,"tab":tab,"rows":0}
	var listed: Dictionary=_virtual_list(root,out,A+"PVPBook_Tab_Revenge/Nd_RevengeList/Nd_ListView/ListView",_revenge,_row_geometry(REVENGE_ROW).size,_build_revenge)
	if not listed.get("ok",false):return listed
	return {"ok":true,"tab":tab,"rows":_revenge.size(),"mounted":int(listed.get("mounted",0))}

func _build_record(entry: Dictionary, key: String) -> Dictionary:
	var kill: bool=str(entry.kind)=="kill"
	var spec: Dictionary={"Panel/Nd_Wanted":{"visible":false},"Panel/Label_Time":{"role":"source_text","text":_time(int(entry.at))},
		"Panel/Nd_ResultMessage/Icon_Kill":{"visible":kill},"Panel/Nd_ResultMessage/Label_Kill":{"visible":kill},
		"Panel/Nd_ResultMessage/Icon_Help":{"visible":false},"Panel/Nd_ResultMessage/Label_Help":{"visible":false},
		"Panel/Nd_ResultMessage/Icon_Death":{"visible":not kill},"Panel/Nd_ResultMessage/Label_Death":{"visible":not kill},
		"Panel/Nd_Opponent/Icon_Class":{"visible":false},"Panel/Nd_Opponent/Label_Name":{"role":"source_text","text":"Lv.%d %s" % [int(entry.level),str(entry.name)]},
		"Panel/Nd_Guild/Icon_Clan":{"visible":false},"Panel/Nd_Guild/Label_Name":{"role":"source_text","text":_clan_name(str(entry.clan))},
		"Panel/Nd_Enemy":{"visible":false}}
	var built: Dictionary=_scene_of(RECORD_ROW,spec,{},key)
	if built.get("ok",false):built["origin"]=_row_geometry(RECORD_ROW).origin
	return built

func _build_revenge(entry: Dictionary, key: String) -> Dictionary:
	var owner: Object=world()
	var name: String=str(owner.get("character_display_name")) if owner!=null and owner.get("character_display_name")!=null else ""
	var spec: Dictionary={"Panel/Label_Time":{"role":"source_text","text":_time(int(entry.at))},
		"Panel/Nd_Name/Label_Name":{"role":"source_text","text":name if not name.is_empty() else "-"},
		"Panel/Nd_Opponent/Icon_Class":{"visible":false},"Panel/Nd_Opponent/Label_Name":{"role":"source_text","text":"Lv.%d %s" % [int(entry.level),str(entry.name)]},
		"Panel/Nd_Guild/Icon_Clan":{"visible":false},"Panel/Nd_Guild/Label_Name":{"role":"source_text","text":_clan_name(str(entry.clan))},
		"Panel/Btn_Revenge":{"activate":Callable(self,"_revenge_tap").bind(entry)}}
	var built: Dictionary=_scene_of(REVENGE_ROW,spec,{},key)
	if built.get("ok",false):built["origin"]=_row_geometry(REVENGE_ROW).origin
	return built

## --- Actions --------------------------------------------------------------------

func _tab(next: String) -> Dictionary:
	if next==tab:return {"ok":true,"same":true}
	tab=next
	_read()
	return _stage()

func _filter(next: String) -> Dictionary:
	if next==filter:return {"ok":true,"same":true}
	filter=next
	return _stage()

func _revenge_tap(entry: Dictionary) -> Dictionary:
	if _dragged():return {"ok":true,"ignored_after_drag":true}
	var owner: Object=world()
	var service: Object=owner.get("ai_users") if owner!=null else null
	var id: String=str(entry.get("id",""))
	var refusal: String=service.revenge_refusal(id) if service!=null else "지금은 이용할 수 없습니다."
	if not refusal.is_empty():
		_message(refusal)
		return {"ok":true,"moved":false,"reason":refusal}
	owner.hud.confirm_source_action("복수","Lv.%d %s\n비용: 다이아 %d · 잔여 복수 횟수 : %d/%d\n복수하시겠습니까?" % [int(entry.level),str(entry.name),int(entry.cost),int(entry.left),STATE.REVENGE_LIMIT],"복수",func(_count: int) -> void: _revenge_confirmed(id))
	return {"ok":true,"moved":false,"asked":true}

func _revenge_confirmed(id: String) -> void:
	var owner: Object=world()
	if owner==null:return
	var result: Dictionary=owner.ai_users.revenge(id)
	_message(str(result.reason))
	if result.get("ok",false):_close_requested()
