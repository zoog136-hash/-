extends "res://scripts/ui/original_ui/source_main_window_kit.gd"
## The original 523 PvP 도감 window (PVPBookScene / PVPBook_All) over the
## TWILIGHT AI users (world.ai_users): the targets of the player's PvP are
## AI users (user decision 2026-12-10).
## - PVP 기록 tab (PVPBook_Tab_Record): one PVPBook_List_Record per recorded
##   kill of / death to an AI user, newest first (time in Korea time, 처치 or
##   사망, the AI user's name and clan). 전체 / 처치 / 사망 filter the list.
##   A row opens the detail of its record (source_main_pvp_opponent_popup.gd)
##   with 복수 and 조롱; PVP 메시지 설정 its popup
##   (source_main_pvp_message_option.gd). Without their scenes the row is only
##   text and the button is not there.
## - 복수 요청 tab (PVPBook_Tab_Revenge): one PVPBook_List_Revenge per death of
##   the last 12 hours to an AI user, with the death time. Btn_Revenge asks in
##   the game's confirmation and moves the player next to him for 다이아
##   (ai_users/pvp_revenge.gd). Its title carries the used count like the
##   original button of PVPBook_Popup_OpponentInfo ("0/1"); this row has no
##   count label of its own.
## - PVP 랭킹 panel (both tabs): the published order of ai_users/pvp_ranking.gd,
##   one PVPBook_List_Ranking per rank, the player's own row, the refresh and
##   reset times. A row opens PVPBook_Popup_Ranking (score, 전적, active 랭커
##   버프); Btn_HelpBox the original rules and buff table.
## Left out: clan emblem pictures (no emblem art).
const ROOT="UI/PVPBookScene.csb"
const RECORD_ROW="UI/PVPBook/PVPBook_List_Record.csb"
const REVENGE_ROW="UI/PVPBook/PVPBook_List_Revenge.csb"
const RANK_ROW="UI/PVPBook/PVPBook_List_Ranking.csb"
const A="PVPBook_All_Layout/"
const POPUP="PVPBook_Popup_Ranking_Layout/RankingInfo/"
const DETAIL=POPUP+"Nd_Rank/Nd_DetailInfo/"
const OTHER_POPUPS=["Black_BG_0","PVPBook_Popup_OpponentInfo_Layout","PVPBook_Popup_MessageBox_Layout","PVPBook_Popup_MessageOption_Layout"]
const ROWS_OF={"record":RECORD_ROW,"revenge":REVENGE_ROW,"rank":RANK_ROW}
const LISTS={"record":A+"PVPBook_Tab_Record/Nd_PVPRecord/Nd_ListView/ListView",
	"revenge":A+"PVPBook_Tab_Revenge/Nd_RevengeList/Nd_ListView/ListView",
	"rank":A+"Nd_PVPRanking/Nd_ListView/ListView"}
const REVIEW=preload("res://scripts/ui/original_ui/source_main_awakening_review.gd")
const FALLBACK_FONT=preload("res://assets/fonts/NotoSansKR.ttf")
const OPTION=preload("res://scripts/ui/original_ui/source_main_pvp_message_option.gd")
const OPPONENT=preload("res://scripts/ui/original_ui/source_main_pvp_opponent_popup.gd")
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
## The spec the mounted window shows, and the list rows' keys per part.
var _bound: Dictionary={}
var _list_keys: Dictionary={}
## The mounted detail popup: {scene, out, spec}; hidden while none is open.
var _popup: Dictionary={}
var _help: RefCounted
## The two popups that stand beside the window's scene, over it.
var _option: RefCounted
var _opponent: RefCounted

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
	if _option!=null:_option.close()
	if _opponent!=null:_opponent.close()
	super.close()
	_popup={}
	_list_keys={}
	_bound={}
	if was_open:last_release=_cache.release(_pack)

func shown_records() -> Array:
	return _records if filter=="all" else _records.filter(func(entry: Dictionary) -> bool: return str(entry.kind)==filter)

## The detail popup's Black_BG covers the window, but the HUD's button router
## asks every visible button: one behind the popup does nothing.
func _behind(method: String, args: Array=[]) -> Callable:
	return Callable(self,"_window_tap").bind(method,args)

func _window_tap(method: String, args: Array) -> Dictionary:
	return {"ok":true,"behind_popup":true} if _popup_shown() else callv(method,args)

func _popup_shown() -> bool:
	return _ranking_shown() or _sheet_open()

func _ranking_shown() -> bool:
	return not _popup.is_empty() and is_instance_valid(_popup.scene) and _popup.scene.visible

func _sheet_open() -> bool:
	return (_option!=null and _option.is_open()) or (_opponent!=null and _opponent.is_open())

## The way back out of the top popup (back_key.gd), invalid without one.
func top_popup_close() -> Callable:
	if _opponent!=null and _opponent.mockery_is_open():return _opponent._mockery._cancel
	if _opponent!=null and _opponent.is_open():return _opponent._close_tap
	if _option!=null and _option.is_open():return _option._cancel
	if _help!=null and _help.is_open():return _help.close
	return _rank_tap.bind("") if _ranking_shown() else Callable()

func _list_input(event: InputEvent, key: String) -> void:
	if not _popup_shown() or not _dragging.is_empty():super._list_input(event,key)

## --- Spec -----------------------------------------------------------------------

func _spec() -> Dictionary:
	var spec: Dictionary={}
	for name: String in OTHER_POPUPS:spec[name]={"exclude":true}
	spec[A+"Nd_FullScreenBG/Img_bg1"]={"role":"consume"}
	spec[A+"Nd_TopMenu/Btn_Close"]={"activate":_behind("_close_requested")}
	var record: bool=tab=="record"
	spec[A+"Nd_TabMenu/Btn_Summary_On"]={"visible":record}
	spec[A+"Nd_TabMenu/Btn_Summary_Off"]={"visible":not record,"activate":_behind("_tab",["record"])}
	spec[A+"Nd_TabMenu/Btn_PvpHelp_On"]={"visible":not record}
	spec[A+"Nd_TabMenu/Btn_PvpHelp_Off"]={"visible":record,"activate":_behind("_tab",["revenge"])}
	spec[A+"Nd_TabMenu/Sprite_New1"]={"visible":false}
	spec[A+"Btn_Message"]={"activate":_behind("_open_option")} if OPTION.offered(_pack) and _users_have("messages") else {"exclude":true}
	_ranking_spec(spec)
	spec[A+"PVPBook_Tab_Record"]={"visible":record} if record else {"exclude":true}
	spec[A+"PVPBook_Tab_Revenge"]={"visible":not record} if not record else {"exclude":true}
	if record:
		var r: String=A+"PVPBook_Tab_Record/"
		spec[r+"Nd_PVPRecord/Nd_Notice"]={"visible":shown_records().is_empty()}
		for pair: Array in [["All","all"],["Kill","kill"],["Death","death"],["Help","help"]]:
			spec[r+"CheckBox_Menu/Btn_%s_On" % pair[0]]={"visible":filter==pair[1]}
			spec[r+"CheckBox_Menu/Btn_%s_Off" % pair[0]]={"visible":filter!=pair[1],"activate":_behind("_filter",[pair[1]])}
	else:
		var v: String=A+"PVPBook_Tab_Revenge/Nd_RevengeList/"
		spec[v+"Nd_Notice"]={"visible":_revenge.is_empty()}
		spec[v+"Btn_Sort"]={"exclude":true}
	_bound=spec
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
	var shown: Dictionary=_popup
	var filled: Dictionary=_fill_window(root,out)
	# A failed build leaves the previous window and its popup mounted.
	if not filled.get("ok",false):_popup=shown
	return filled

func _fill_window(root: Node2D, out: Dictionary) -> Dictionary:
	_list_keys={}
	_popup={}
	var ranking: Dictionary=_fill_ranking(root,out)
	if not ranking.get("ok",false):return ranking
	var filled: Dictionary=_fill_tab(root,out)
	if filled.get("ok",false) and not _detail.is_empty():
		var popup: Dictionary=_show_popup(root)
		if not popup.get("ok",false):return popup
	if filled.get("ok",false):filled["ranking"]=ranking
	return filled

func _fill_tab(root: Node2D, out: Dictionary) -> Dictionary:
	var rows: Array=shown_records() if tab=="record" else _revenge
	var listed: Dictionary=_fill_rows(root,out,tab,rows)
	if not listed.get("ok",false):return listed
	var filled: Dictionary={"ok":true,"tab":tab,"rows":rows.size(),"mounted":listed.mounted}
	if tab=="record":filled["filter"]=filter
	return filled

## The rows of one part (record / revenge / rank) in its original ListView.
## A list that is already mounted keeps its row scenes: each takes the texts,
## pictures and target of the entry that is now in its place.
func _fill_rows(root: Node2D, out: Dictionary, part: String, rows: Array) -> Dictionary:
	var key: String=str(_list_keys.get(part,""))
	if key.is_empty():
		if rows.is_empty():return {"ok":true,"mounted":0}
		var listed: Dictionary=_virtual_list(root,out,LISTS[part],rows,_row_geometry(ROWS_OF[part]).size,_build_row.bind(part))
		if not listed.get("ok",false):return listed
		for name: String in _scrolls:
			if name.ends_with("/"+LISTS[part]):_list_keys[part]=name
		return {"ok":true,"mounted":int(listed.get("mounted",0))}
	if not _scrolls.has(key):return _fail("source_pvp_book_list_not_mounted")
	var view: Dictionary=_scrolls[key]
	for i: int in view.mounted.keys():
		if i>=rows.size() or _write_row(view.mounted[i],part,rows[i]):continue
		# Built again below.
		var previous: Node2D=view.mounted[i]
		view.mounted.erase(i)
		previous.hide()
		previous.queue_free()
	view.rows=rows
	view.count=rows.size()
	view.min=minf(0.0,view.size.y-view.count*view.pitch+(view.pitch-view.extent.y))
	view.prune=true
	var at: float=clampf(view.value,view.min,0.0)
	var mounted: Dictionary=_mount_list_rows(key,view,at)
	if not mounted.get("ok",false):return mounted
	_scroll_to(key,at)
	return {"ok":true,"mounted":view.mounted.size()}

func _build_row(entry: Variant, key: String, part: String) -> Dictionary:
	# The row's button reads its present entry from `target`.
	var target: Dictionary={"entry":entry}
	var cell: Dictionary={"target":target,"out":{},"spec":_row_spec(part,entry,target)}
	var built: Dictionary=_scene_of(ROWS_OF[part],cell.spec,cell.out,key)
	if not built.get("ok",false):return built
	built["origin"]=_row_geometry(ROWS_OF[part]).origin
	cell["fallback"]=_fallback_font(built.scene,cell.out)
	built.scene.set_meta("pvp_book_row",cell)
	if part=="rank":_class_picture(built.scene,cell.out,"Panel/Icon_Class",_who(entry)["class"],true)
	elif part=="revenge":_revenge_title(built.scene,cell.out,entry)
	return built

## A text's font is chosen when its scene is built: a name with a glyph that
## the original font lacks is drawn by the game's own font (sprite_scene).
## Such a scene is built again instead of being written for the next name.
static func _fallback_font(scene: Node2D, out: Dictionary) -> bool:
	for key: String in out:
		if out[key].kind!="Text" or not (key.ends_with("/Label_Name") or key.ends_with("/Label_Guild")):continue
		var player: Dictionary=scene.project_player(out[key].chain) if not (out[key].chain as Array).is_empty() else {"ok":true,"player":scene}
		var node: Variant=player.player.source_nodes.get(int(out[key].offset)) if player.get("ok",false) else null
		if is_instance_valid(node) and node.has_meta("source_text") and node.get_meta("source_text").original_font==FALLBACK_FONT:return true
	return false

## False when the row has to be built again for `entry`.
func _write_row(scene: Node2D, part: String, entry: Variant) -> bool:
	var cell: Dictionary=scene.get_meta("pvp_book_row")
	if cell.fallback and entry!=cell.target.entry:return false
	var spec: Dictionary=_row_spec(part,entry,cell.target)
	if not _apply_changed_bindings(scene,cell.out,cell.spec,spec):return false
	if part=="rank" and entry!=cell.target.entry:_class_picture(scene,cell.out,"Panel/Icon_Class",_who(entry)["class"],true)
	elif part=="revenge" and entry!=cell.target.entry:_revenge_title(scene,cell.out,entry)
	cell.target.entry=entry
	cell.spec=spec
	return true

func _row_spec(part: String, entry: Variant, target: Dictionary) -> Dictionary:
	if part=="record":
		var spec: Dictionary=_record_spec(entry)
		if OPPONENT.offered(_pack) and _users_have("messages"):spec["Panel/Button"]={"activate":_behind("_row_tap",["record",target])}
		return spec
	return _revenge_spec(entry,target) if part=="revenge" else _rank_row_spec(entry,target)

func _row_tap(part: String, target: Dictionary) -> Dictionary:
	if part=="record":return _record_tap(target.entry)
	return _revenge_tap(target.entry) if part=="revenge" else _rank_tap(target.entry)

func _record_spec(entry: Dictionary) -> Dictionary:
	var kill: bool=str(entry.kind)=="kill"
	var help: bool=str(entry.kind)=="help"
	return {"Panel/Nd_Wanted":{"visible":false},"Panel/Label_Time":{"role":"source_text","text":_time(int(entry.at))},
		"Panel/Nd_ResultMessage/Icon_Kill":{"visible":kill},"Panel/Nd_ResultMessage/Label_Kill":{"visible":kill},
		"Panel/Nd_ResultMessage/Icon_Help":{"visible":help},"Panel/Nd_ResultMessage/Label_Help":{"visible":help},
		"Panel/Nd_ResultMessage/Icon_Death":{"visible":not kill and not help},"Panel/Nd_ResultMessage/Label_Death":{"visible":not kill and not help},
		"Panel/Nd_Opponent/Icon_Class":{"visible":false},"Panel/Nd_Opponent/Label_Name":{"role":"source_text","text":"Lv.%d %s" % [int(entry.level),str(entry.name)]},
		"Panel/Nd_Guild/Icon_Clan":{"visible":false},"Panel/Nd_Guild/Label_Name":{"role":"source_text","text":_clan_name(str(entry.clan))},
		"Panel/Nd_Enemy":{"visible":false}}

func _revenge_spec(entry: Dictionary, target: Dictionary) -> Dictionary:
	var owner: Object=world()
	var name: String=str(owner.get("character_display_name")) if owner!=null and owner.get("character_display_name")!=null else ""
	return {"Panel/Label_Time":{"role":"source_text","text":_time(int(entry.at))},
		"Panel/Nd_Name/Label_Name":{"role":"source_text","text":name if not name.is_empty() else "-"},
		"Panel/Nd_Opponent/Icon_Class":{"visible":false},"Panel/Nd_Opponent/Label_Name":{"role":"source_text","text":"Lv.%d %s" % [int(entry.level),str(entry.name)]},
		"Panel/Nd_Guild/Icon_Clan":{"visible":false},"Panel/Nd_Guild/Label_Name":{"role":"source_text","text":_clan_name(str(entry.clan))},
		"Panel/Btn_Revenge":{"activate":_behind("_row_tap",["revenge",target])}}

func _revenge_title(scene: Node2D, out: Dictionary, entry: Dictionary) -> void:
	var located: Dictionary=_locate(scene,out,"Panel/Btn_Revenge")
	if located.get("ok",false):located.player.source_nodes[located.offset].get_meta("source_button")._title.set_source_text("복수" if int(entry.limit)==0 else "복수 %d/%d" % [entry.used,entry.limit])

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
	spec[path+label]={"visible":rank>3,"role":"source_text","text":str(rank)}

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
	spec[A+"Btn_HelpBox"]={"activate":_behind("_open_rules")}
	var own: String=A+"PVPBook_List_Ranking/Panel/"
	_rank_spec(spec,own,"BitmapFontLabel",ranking.rank(STATE.PLAYER))
	spec[own+"Label_Name"]={"role":"source_text","text":_who(STATE.PLAYER).name}
	spec[own+"Label_PVPCount"]={"role":"source_text","text":str(ranking.score(STATE.PLAYER))}
	spec[own+"Button"]={"activate":_behind("_rank_tap",[STATE.PLAYER])}
	spec[own+"Fx_Select_RankingList"]={"visible":false}
	spec["Black_BG"]={"exclude":true}
	spec["PVPBook_Popup_Ranking_Layout"]={"exclude":true}

## The detail popup alone: the same scene without the window behind it.
func _popup_spec() -> Dictionary:
	var spec: Dictionary={}
	for name: String in OTHER_POPUPS+["PVPBook_All_Layout"]:spec[name]={"exclude":true}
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
	return spec

## Puts the detail of `_detail` over the window. Its scene is built once per
## mounted window and written again for the next row.
func _show_popup(root: Node2D) -> Dictionary:
	var spec: Dictionary=_popup_spec()
	if not _popup.is_empty() and ((_popup.fallback and _popup.id!=_detail) or not _apply_changed_bindings(_popup.scene,_popup.out,_popup.spec,spec)):
		_popup.scene.hide()
		_popup.scene.queue_free()
		_popup={}
	if _popup.is_empty():
		var out: Dictionary={}
		var built: Dictionary=_scene_of(ROOT,spec,out)
		if not built.get("ok",false):return built
		root.add_child(built.scene)
		_popup={"scene":built.scene,"out":out,"id":"","fallback":_fallback_font(built.scene,out)}
	_popup.spec=spec
	if _popup.id!=_detail:_class_picture(_popup.scene,_popup.out,DETAIL+"Icon_Class",_who(_detail)["class"],false)
	_popup.id=_detail
	_popup.scene.show()
	return {"ok":true}

func _ranked_ids() -> Array:
	return _ranking().order.map(func(entry: Array) -> String: return entry[0])

func _fill_ranking(root: Node2D, out: Dictionary) -> Dictionary:
	var ids: Array=_ranked_ids()
	_class_picture(root,out,A+"PVPBook_List_Ranking/Panel/Icon_Class",_who(STATE.PLAYER)["class"],false)
	_timer=Timer.new()
	_timer.autostart=true
	_timer.timeout.connect(_tick)
	root.add_child(_timer)
	var listed: Dictionary=_fill_rows(root,out,"rank",ids)
	return {"ok":true,"rows":ids.size(),"mounted":listed.mounted} if listed.get("ok",false) else listed

func _rank_row_spec(id: String, target: Dictionary) -> Dictionary:
	var spec: Dictionary={"Panel/Label_Name":{"role":"source_text","text":_who(id).name},
		"Panel/Label_PVPCount":{"role":"source_text","text":str(_ranking().score(id))},
		"Panel/Button":{"activate":_behind("_row_tap",["rank",target])},"Panel/Fx_Select_RankingList":{"visible":false}}
	_rank_spec(spec,"Panel/","BitmapFontLabel",_ranking().rank(id))
	return spec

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

## What the mounted panel shows; a change is written into it (_refresh_shown).
## Other users' scores wait for the refresh, so off-field fights change nothing.
func _ranking_mark() -> Array:
	var ranking: RefCounted=_ranking()
	var book: Array=_state().state.pvp_book
	var open: Array=_state().revenge_targets().map(func(row: Dictionary) -> int:return row.used) if tab=="revenge" else []
	return [ranking.week,ranking.sorts,ranking.score(STATE.PLAYER),book.size(),int(book[-1].get("at",0)) if not book.is_empty() else 0,open]

func _tick() -> void:
	if not is_open() or _state()==null or not _dragging.is_empty():return
	if _opponent!=null and _opponent.is_open():_opponent.tick()
	_state().refresh_ranking()
	if _ranking_mark()!=_shown:
		if not _refresh_shown():_stage()
		return
	var times: Array[String]=_times()
	for pair: Array in [["Label_Time",times[0]],["Nd_PVPRanking/Nd_TitleBar/Label_Update",times[1]]]:
		var located: Dictionary=_locate(_scene,_out,A+pair[0])
		if located.get("ok",false) and located.player.set_bound_text(located.offset,pair[1]).get("ok",false):_bound[A+pair[0]]["text"]=pair[1]

## Writes the new ranks, the own row, the shown tab's rows and an open detail
## into the mounted window. False when a part could not be written.
func _refresh_shown() -> bool:
	if not _read().get("ok",false):return false
	var before: Dictionary=_bound
	if not _apply_changed_bindings(_scene,_out,before,_spec()):return false
	var ids: Array=_ranked_ids()
	var ranks: Dictionary=_fill_rows(_scene,_out,"rank",ids)
	var filled: Dictionary=_fill_tab(_scene,_out)
	if not ranks.get("ok",false) or not filled.get("ok",false):return false
	filled["ranking"]={"ok":true,"rows":ids.size(),"mounted":ranks.mounted}
	last_result["filled"]=filled
	return _detail.is_empty() or _show_popup(_scene).get("ok",false)

func _rank_tap(id: String) -> Dictionary:
	if not id.is_empty() and _dragged():return {"ok":true,"ignored_after_drag":true}
	_detail=id
	if not is_open():return {"ok":true,"handled":false}
	if not id.is_empty():return _show_popup(_scene)
	if not _popup.is_empty():_popup.scene.hide()
	return {"ok":true}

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

func _users_have(part: String) -> bool:
	var owner: Object=world()
	var service: Variant=owner.get("ai_users") if owner!=null else null
	return service is Object and service.get(part)!=null

func _open_option() -> Dictionary:
	if _option==null:
		var popup: RefCounted=OPTION.new()
		var ready: Dictionary=popup.configure(_pack,hud())
		if not ready.get("ok",false):return ready
		_option=popup
	return _over(_option.open(_parent.get_ref(),self,world().ai_users.messages))

func _record_tap(entry: Dictionary) -> Dictionary:
	if _dragged():return {"ok":true,"ignored_after_drag":true}
	if _opponent==null:
		var popup: RefCounted=OPPONENT.new()
		var ready: Dictionary=popup.configure(_pack,hud())
		if not ready.get("ok",false):return ready
		_opponent=popup
	return _over(_opponent.open(_parent.get_ref(),self,entry.duplicate(true)))

## While one of them is open the HUD's button router passes the window by
## (source_main_hud.gd _collect_native_buttons skips a node with this mark), so
## a touch reaches the popup's own text field or nothing.
const COVERED="source_asset_scene"
func cover_window() -> void:
	if not is_instance_valid(_scene):return
	if _sheet_open():_scene.set_meta(COVERED,true)
	elif _scene.has_meta(COVERED):_scene.remove_meta(COVERED)

func _stage() -> Dictionary:
	var result: Dictionary=super._stage()
	cover_window()
	return result

func _over(opened: Dictionary) -> Dictionary:
	cover_window()
	if not opened.get("ok",false):print("PVP_BOOK_POPUP ",JSON.stringify(opened).left(400))
	return opened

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
	var revenge: Object=world().ai_users.revenge
	var offer: Dictionary=revenge.quote(entry.id,entry.at)
	if not offer.ok:
		_message(offer.reason)
		return {"ok":true,"moved":false,"refused":offer.reason}
	var body: String="%s\n비용 : 다이아 %d\n%s" % [revenge.question(offer.name),offer.cost,revenge.count_text(offer.used,offer.limit)]
	REVIEW.request(hud(),"복수",body,"확인",func(_count: int) -> void:_revenge_use(offer.id,offer.at,offer.cost))
	return {"ok":true,"moved":false,"asked":true}

## Arrived beside a hostile user: the window closes like the other teleport
## windows, so he can be seen. A refusal leaves it open.
func _revenge_use(id: String, at: int, cost: int) -> void:
	var result: Dictionary=await world().ai_users.revenge.use(id,at,cost)
	_message(result.reason)
	if result.ok and is_open():_close_requested()
