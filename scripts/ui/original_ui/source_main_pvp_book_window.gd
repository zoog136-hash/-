extends "res://scripts/ui/original_ui/source_main_window_kit.gd"
## The original 523 PvP 도감 window (PVPBookScene / PVPBook_All) over the
## TWILIGHT AI users (world.ai_users): the targets of the player's PvP are
## AI users (user decision 2026-12-10).
## - PVP 기록 tab (PVPBook_Tab_Record): one PVPBook_List_Record per recorded
##   kill of / death to an AI user, newest first (time in Korea time, 처치 or
##   사망, the AI user's name and clan). 전체 / 처치 / 사망 filter the list.
## - 복수 요청 tab (PVPBook_Tab_Revenge): one PVPBook_List_Revenge per AI user
##   the player holds a grudge against (killed the player; the existing
##   grudge time), with the death time. Btn_Revenge names the original
##   PVPBook Revenge / RevengeTeleport cost (젬 10); the revenge teleport has
##   no TWILIGHT feature yet, so it moves nothing.
## - PVP 랭킹 panel (both tabs): the published order of ai_users/pvp_ranking.gd,
##   one PVPBook_List_Ranking per rank, the player's own row, the refresh and
##   reset times. A row opens PVPBook_Popup_Ranking (score, 전적, active 랭커
##   버프); Btn_HelpBox the original rules and buff table.
## Left out (online only or no original rule here): PVP 메시지 설정, 조롱,
## the opponent / message popups and clan emblem pictures (no emblem art).
const ROOT="UI/PVPBookScene.csb"
const RECORD_ROW="UI/PVPBook/PVPBook_List_Record.csb"
const REVENGE_ROW="UI/PVPBook/PVPBook_List_Revenge.csb"
const RANK_ROW="UI/PVPBook/PVPBook_List_Ranking.csb"
const A="PVPBook_All_Layout/"
const POPUP="PVPBook_Popup_Ranking_Layout/RankingInfo/"
const DETAIL=POPUP+"Nd_Rank/Nd_DetailInfo/"
const HELP=preload("res://scripts/ui/original_ui/source_main_pvp_help_window.gd")
const BLEND=preload("res://scripts/ui/original_ui/source_blend.gd")
const MATERIAL=preload("res://scripts/ui/original_ui/source_material.gd")
const CLASS_FILTER=preload("res://scripts/ui/original_ui/source_class_filter.gd")
## UIStaticTextData_Korean PVPBOOK_ALL\LABEL_TIME and UITextData_Korean 15191.
const RESET_TEXT="랭킹 초기화 남은 시간 : %s"
const UPDATE_TEXT="PVP점수 갱신 : %s"
const BASE=preload("res://scripts/lineagem_base508.gd")
const STATE=preload("res://scripts/ai_users/ai_user_state.gd")
var tab: String="record"
## record filter: all / kill / death.
var filter: String="all"
var _records: Array=[]
var _revenge: Array=[]
## The id whose ranking detail popup is open ("" none).
var _detail: String=""
var _timer: Timer
var _shown: Array=[]
var _help: RefCounted

func required_members() -> Array[String]:
	return [ROOT,"UI/PVPBook/PVPBook_All.csb","UI/PVPBook/PVPBook_Tab_Record.csb","UI/PVPBook/PVPBook_Tab_Revenge.csb",RECORD_ROW,REVENGE_ROW,RANK_ROW]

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
	_detail=""
	if not is_open():_cache.remember(_pack)
	return open_window(parent)

## Closing returns what the window added to the shared UI caches.
var _cache=preload("res://scripts/ui/original_ui/source_window_cache_floor.gd").new()
var last_release: Dictionary={}
func close() -> void:
	var was_open: bool=is_open()
	if _help!=null:_help.close()
	super.close()
	if was_open:last_release=_cache.release(_pack)

func shown_records() -> Array:
	return _records if filter=="all" else _records.filter(func(entry: Dictionary) -> bool: return str(entry.kind)==filter)

## --- Spec -----------------------------------------------------------------------

func _spec() -> Dictionary:
	var spec: Dictionary={}
	for name: String in ["Black_BG_0","PVPBook_Popup_OpponentInfo_Layout","PVPBook_Popup_MessageBox_Layout","PVPBook_Popup_MessageOption_Layout"]:spec[name]={"exclude":true}
	spec[A+"Nd_FullScreenBG/Img_bg1"]={"role":"consume"}
	spec[A+"Nd_TopMenu/Btn_Close"]={"activate":Callable(self,"_close_requested")}
	var record: bool=tab=="record"
	spec[A+"Nd_TabMenu/Btn_Summary_On"]={"visible":record}
	spec[A+"Nd_TabMenu/Btn_Summary_Off"]={"visible":not record,"activate":Callable(self,"_tab").bind("record")}
	spec[A+"Nd_TabMenu/Btn_PvpHelp_On"]={"visible":not record}
	spec[A+"Nd_TabMenu/Btn_PvpHelp_Off"]={"visible":record,"activate":Callable(self,"_tab").bind("revenge")}
	spec[A+"Nd_TabMenu/Sprite_New1"]={"visible":false}
	spec[A+"Btn_Message"]={"exclude":true}
	_ranking_spec(spec)
	spec[A+"PVPBook_Tab_Record"]={"visible":record} if record else {"exclude":true}
	spec[A+"PVPBook_Tab_Revenge"]={"visible":not record} if not record else {"exclude":true}
	if record:
		var r: String=A+"PVPBook_Tab_Record/"
		spec[r+"Nd_PVPRecord/Nd_Notice"]={"visible":shown_records().is_empty()}
		for pair: Array in [["All","all"],["Kill","kill"],["Death","death"],["Help","help"]]:
			spec[r+"CheckBox_Menu/Btn_%s_On" % pair[0]]={"visible":filter==pair[1]}
			spec[r+"CheckBox_Menu/Btn_%s_Off" % pair[0]]={"visible":filter!=pair[1],"activate":Callable(self,"_filter").bind(pair[1])}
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
	var ranking: Dictionary=_fill_ranking(root,out)
	if not ranking.get("ok",false):return ranking
	var filled: Dictionary=_fill_tab(root,out)
	if filled.get("ok",false):filled["ranking"]=ranking
	return filled

func _fill_tab(root: Node2D, out: Dictionary) -> Dictionary:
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
	var help: bool=str(entry.kind)=="help"
	var spec: Dictionary={"Panel/Nd_Wanted":{"visible":false},"Panel/Label_Time":{"role":"source_text","text":_time(int(entry.at))},
		"Panel/Nd_ResultMessage/Icon_Kill":{"visible":kill},"Panel/Nd_ResultMessage/Label_Kill":{"visible":kill},
		"Panel/Nd_ResultMessage/Icon_Help":{"visible":help},"Panel/Nd_ResultMessage/Label_Help":{"visible":help},
		"Panel/Nd_ResultMessage/Icon_Death":{"visible":not kill and not help},"Panel/Nd_ResultMessage/Label_Death":{"visible":not kill and not help},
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

## --- PVP 랭킹 --------------------------------------------------------------------

func _ranking() -> RefCounted:
	var state: Object=_state()
	return state.ranking if state!=null else null

static func _clock(seconds: int) -> String:
	if seconds>=86400:return "%d일 %02d:%02d" % [seconds/86400,(seconds/3600)%24,(seconds/60)%60]
	return "%02d:%02d:%02d" % [seconds/3600,(seconds/60)%60,seconds%60]

func _times() -> Array[String]:
	var now: int=_state().now()
	var left: int=_ranking().refresh_left(now)
	return [RESET_TEXT % _clock(_ranking().week_end(now)-now),UPDATE_TEXT % ("%02d:%02d" % [left/60,left%60])]

## Rank pictures: Image_1..3 for the medals, the number from 4, Image_0 (the
## original dash) without a rank.
static func _rank_spec(spec: Dictionary, path: String, label: String, rank: int) -> void:
	for n: int in range(4):spec[path+"Image_%d" % n]={"visible":n==rank}
	spec[path+label]={"visible":rank>3}
	if rank>3:spec[path+label].merge({"role":"source_text","text":str(rank)})

func _who(id: String) -> Dictionary:
	if id!=STATE.PLAYER:
		var member: Dictionary=_state().member(id)
		var stem: String=str(member.get("class_id",""))
		return {"name":str(member.get("name","-")),"clan":_clan_name(str(member.get("clan",""))),"class":"magician" if stem=="wizard" else stem}
	var owner: Object=world()
	var own: Variant=owner.get("clan523")
	var stem: Variant=CLASS_FILTER.BUTTON_CLASS.find_key(BASE.source_class_id(str(owner.get("job_class"))))
	return {"name":str(owner.get("character_display_name")),"clan":str(own.state.get("name","-")) if own!=null and own.has_clan() else "-","class":str(stem) if stem!=null else ""}

func _ranking_spec(spec: Dictionary) -> void:
	var ranking: RefCounted=_ranking()
	_state().refresh_ranking()
	_shown=_ranking_mark()
	var panel: String=A+"Nd_PVPRanking/"
	var times: Array[String]=_times()
	spec[A+"Label_Time"]={"role":"source_text","text":times[0]}
	spec[panel+"Nd_TitleBar/Label_Update"]={"role":"source_text","text":times[1]}
	spec[panel+"Nd_Notice"]={"visible":ranking.order.is_empty()}
	spec[panel+"Btn_Sort"]={"exclude":true}
	spec[A+"Btn_HelpBox"]={"activate":Callable(self,"_open_rules")}
	var own: String=A+"PVPBook_List_Ranking/Panel/"
	_rank_spec(spec,own,"BitmapFontLabel",ranking.rank(STATE.PLAYER))
	spec[own+"Label_Name"]={"role":"source_text","text":_who(STATE.PLAYER).name}
	spec[own+"Label_PVPCount"]={"role":"source_text","text":str(ranking.score(STATE.PLAYER))}
	spec[own+"Button"]={"activate":Callable(self,"_rank_tap").bind(STATE.PLAYER)}
	spec[own+"Fx_Select_RankingList"]={"visible":false}
	if _detail.is_empty():
		spec["Black_BG"]={"exclude":true}
		spec["PVPBook_Popup_Ranking_Layout"]={"exclude":true}
	else:_popup_spec(spec)

func _popup_spec(spec: Dictionary) -> void:
	var ranking: RefCounted=_ranking()
	var own: bool=_detail==STATE.PLAYER
	var who: Dictionary=_who(_detail)
	var totals: Dictionary=_state().pvp_totals(_detail)
	var active: Dictionary=ranking.band(ranking.held_rank(_detail))
	spec["Black_BG"]={"role":"consume"}
	_rank_spec(spec,DETAIL,"BitmapFontLabel_1",ranking.rank(_detail))
	spec[DETAIL+"Label_Name"]={"role":"source_text","text":who.name}
	spec[DETAIL+"Label_Guild"]={"role":"source_text","text":who.clan}
	spec[DETAIL+"Icon_Clan"]={"visible":false}
	spec[DETAIL+"Nd_Count_OneSelf"]={"visible":own}
	spec[DETAIL+"Nd_Count_User"]={"visible":not own}
	var at_refresh: int=ranking.order[ranking.rank(_detail)-1][1] if ranking.rank(_detail)>0 else 0
	spec[DETAIL+"Nd_Count_OneSelf/Count_0"]={"role":"source_text","text":str(ranking.score(_detail))}
	spec[DETAIL+"Nd_Count_OneSelf/Count_1"]={"role":"source_text","text":str(at_refresh)}
	spec[DETAIL+"Nd_Count_User/Count"]={"role":"source_text","text":str(ranking.score(_detail))}
	for pair: Array in [["Kill","kills"],["Death","deaths"],["Help","assists"]]:
		spec[POPUP+"Nd_Score/Nd_ResultMessage/Label_%sCount" % pair[0]]={"role":"source_text","text":_number(totals[pair[1]])}
	spec[POPUP+"Nd_Benefit/Icon_Buff"]={"visible":not active.is_empty()}
	spec[POPUP+"Nd_Benefit/Label_Buff"]={"role":"source_text","text":"\n".join(ranking.shown_lines(active)) if not active.is_empty() else "적용 중인 랭커 버프가 없습니다."}
	spec[POPUP+"Btn_Close"]={"activate":Callable(self,"_rank_tap").bind("")}

func _fill_ranking(root: Node2D, out: Dictionary) -> Dictionary:
	var ids: Array=_ranking().order.map(func(entry: Array) -> String: return entry[0])
	_class_picture(root,out,A+"PVPBook_List_Ranking/Panel/Icon_Class",_who(STATE.PLAYER)["class"],false)
	if not _detail.is_empty():_class_picture(root,out,DETAIL+"Icon_Class",_who(_detail)["class"],false)
	_timer=Timer.new()
	_timer.autostart=true
	_timer.timeout.connect(_tick)
	root.add_child(_timer)
	if ids.is_empty():return {"ok":true,"rows":0}
	var listed: Dictionary=_virtual_list(root,out,A+"Nd_PVPRanking/Nd_ListView/ListView",ids,_row_geometry(RANK_ROW).size,_build_rank)
	return {"ok":true,"rows":ids.size(),"mounted":int(listed.get("mounted",0))} if listed.get("ok",false) else listed

func _build_rank(id: String, key: String) -> Dictionary:
	var who: Dictionary=_who(id)
	var spec: Dictionary={"Panel/Label_Name":{"role":"source_text","text":who.name},
		"Panel/Label_PVPCount":{"role":"source_text","text":str(_ranking().score(id))},
		"Panel/Button":{"activate":Callable(self,"_rank_tap").bind(id)},"Panel/Fx_Select_RankingList":{"visible":false}}
	_rank_spec(spec,"Panel/","BitmapFontLabel",_ranking().rank(id))
	var row_out: Dictionary={}
	var built: Dictionary=_scene_of(RANK_ROW,spec,row_out,key)
	if built.get("ok",false):
		built["origin"]=_row_geometry(RANK_ROW).origin
		_class_picture(built.scene,row_out,"Panel/Icon_Class",who["class"],true)
	return built

## Atlas_Icon Icn_<class>_Off(_Gray).png on the authored class sprite (every
## class frame has the authored knight frame's size); hidden without one.
func _class_picture(root: Node2D, out: Dictionary, path: String, stem: String, gray: bool) -> bool:
	var located: Dictionary=_locate(root,out,path)
	if not located.get("ok",false):return false
	var node: Variant=located.player.source_nodes.get(located.offset)
	if not is_instance_valid(node) or not node.has_meta("source_sprite") or not node.has_meta("source_blend"):return false
	var texture: Texture2D=_pack.texture({"path":"Icn_%s_Off%s.png" % [stem,"_Gray" if gray else ""],"plistFile":"UI_Resource/Atlas_Icon.plist","resourceType":1},true) if not stem.is_empty() else null
	var sprite: Sprite2D=node.get_meta("source_sprite")
	var material: ShaderMaterial=BLEND.material(texture,node.get_meta("source_blend")) if texture!=null else null
	node.visible=material!=null
	if material==null:return false
	sprite.texture=texture
	sprite.material=material
	MATERIAL.bind_display(sprite,node.get_meta("source_display_color",Color.WHITE))
	return true

## What the mounted panel shows; a change mounts it again. Other users' scores
## wait for the refresh, so the off-field fights never mount the window.
func _ranking_mark() -> Array:
	var ranking: RefCounted=_ranking()
	return [ranking.week,ranking.sorts,ranking.score(STATE.PLAYER)]

func _tick() -> void:
	if not is_open() or _state()==null or not _dragging.is_empty():return
	_state().refresh_ranking()
	if _ranking_mark()!=_shown:
		_read()
		_stage()
		return
	var times: Array[String]=_times()
	for pair: Array in [["Label_Time",times[0]],["Nd_PVPRanking/Nd_TitleBar/Label_Update",times[1]]]:
		var located: Dictionary=_locate(_scene,_out,A+pair[0])
		if located.get("ok",false):located.player.set_bound_text(located.offset,pair[1])

func _rank_tap(id: String) -> Dictionary:
	if not id.is_empty() and _dragged():return {"ok":true,"ignored_after_drag":true}
	_detail=id
	return _stage()

func _open_rules() -> Dictionary:
	if _help==null:
		_help=HELP.new()
		var ready: Dictionary=_help.configure(_pack,hud())
		if not ready.get("ok",false):
			_help=null
			return ready
	_help.source=_ranking().rows()
	return _help.open_window(_parent.get_ref())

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
	# The revenge teleport has no feature here: release builds give the
	# original generic notice, developer builds name the open point.
	_message("%s 복수 · 원본 비용 젬 10 · 복수 순간이동 미해석" % str(entry.name) if preload("res://scripts/boot/build_flags.gd").developer_ui() else "지금은 이용할 수 없습니다.")
	return {"ok":true,"moved":false}
