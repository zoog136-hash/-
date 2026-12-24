extends "res://scripts/ui/original_ui/source_main_window_kit.gd"
const FeatureReview=preload("res://scripts/ui/original_ui/source_main_awakening_review.gd")
## The original 523 스케줄 window (Schedule_All with Schedule_Tap_Hunt) over
## the existing 자동사냥 지역 feature (world.auto_hunting_destinations,
## built from the original AutoSchedule / AutoScheduleCategory rows). The
## three category buttons are the original categories SpecialDungeon (특수
## 던전), Field (아덴 필드) and Hadin (하딘의 텔레포트); each hunting ground is
## its category's original row (Schedule_List_Hunt_Special / _Field /
## _Teleport: name, the original teleport cost, the Adena icon for an Adena
## charge). Selecting a ground shows the existing movement assessment;
## 스케줄 시작 moves there through world.auto_hunting_move (quote -> HUD
## confirmation; the world repeats every check, charges and saves) and turns
## AUTO and the schedule route (inventory_maintenance.schedule_begin: the saved
## options and the daily limits) on, 스케줄 중지 turns both off. The 옵션 tab
## (Schedule_Tap_Option, source_schedule_option_bindings.gd) shows the schedule return options of
## inventory_maintenance (the state the TWILIGHT settings screen edits) on
## the original option widgets, and its help opens the original
## Schedule_Tooltip; when the pack has no option tab layout the 옵션 button
## opens the existing 자동사냥 panel instead.
## Without a tapped ground 스케줄 시작 takes the first ground of the active list
## that may be hunted now, and the route goes on with the list by priority when a
## category's time is used up. No automatic registration or offline play.
const OPTION=preload("res://scripts/ui/original_ui/source_schedule_option_bindings.gd")
const SCHEDULE=preload("res://scripts/warehouse/schedule_return.gd")
const MAP_TRAVEL=preload("res://scripts/maps/current523_map_teleport.gd")
const REPORT="UI/Schedule/Schedule_Popup_Report.csb"
const REPORT_ROW="UI/Schedule/Schedule_List_Popup_Report.csb"
var _report_open: bool=false
const ROOT="UI/Schedule/Schedule_All.csb"
## The option tab's help (SCHEDULE_TOOLTIP\ND\PANEL_3 texts). A literal here
## so the UI pack builder includes the scene (OPTION.TOOLTIP is the same path).
const TOOLTIP="UI/Schedule/Schedule_Tooltip.csb"
const ROWS={1:"UI/Schedule/Schedule_List_Hunt_Special.csb",11:"UI/Schedule/Schedule_List_Hunt_Field.csb",21:"UI/Schedule/Schedule_List_Hunt_Teleport.csb"}
## Original AutoScheduleCategory.ID -> Schedule_Tap_Hunt category panel.
const PANELS={1:"Panel_Special",11:"Panel_Field",21:"Panel_Teleport"}
var _grounds: Dictionary={}
var _editor: bool=false
var _presets: Dictionary={}
var category: int=11
var selected: int=-1
## hunt / option.
var tab: String="hunt"
var _option_layout: Dictionary={}
var _option_layout_pack: int=0

func required_members() -> Array[String]:
	return [ROOT,ROWS[1],ROWS[11],ROWS[21]]

func _root_member() -> String:
	return REPORT if _report_open else ROOT

func _entries() -> Array:
	var owner: Object=world()
	if owner==null or not owner.has_method("auto_hunting_destinations"):return []
	return owner.call("auto_hunting_destinations").get("entries",[])

func open(parent: Node) -> Dictionary:
	_report_pack=null
	_report_checked=false
	_grounds.clear()
	for entry: Dictionary in _entries():
		if PANELS.has(int(entry.category.ID)):_grounds[int(entry.schedule.ID)]=entry
	if _grounds.is_empty():return _fail("source_schedule_window_destinations_unavailable")
	_editor=maintenance()!=null and SCHEDULE.constant([52404,"AutoScheduleSlotSize"]).get("value",-1)==SCHEDULE.MANUAL_SLOTS
	selected=-1
	tab="hunt"
	_report_open=false
	return open_window(parent)

func close() -> void:
	_report_pack=null
	_report_checked=false
	_report_open=false
	_grounds.clear()
	_presets={}
	_editor=false
	super.close()

func _auto_on() -> bool:
	var owner: Object=world()
	var player: Variant=owner.get("player") if owner!=null else null
	return player is Object and bool((player as Object).get("auto_enabled"))

## The ground's name without its internal [tags] ("[필드] [글루디오] 깊은 어둠의
## 숲속" -> "깊은 어둠의 숲속"), as the map teleport list falls back to it
## (_strip_tags). TWILIGHT approximation: no table holds a unique per-ground
## client label. Territories.DescID texts repeat ("거친 황야" for four field
## grounds, "용의 계곡", "엘모어 전초기지" twice), and so do the destination
## territories' ("알비노 분지", "고룡의 성지"). Label_Title is auto-sized and its
## ListView_Title (195 wide) does not clip, so the tagged name ran under the
## coin and price. The list, the confirmation and the report share this name.
static func entry_name(entry: Dictionary) -> String:
	var territory: Variant=entry.get("hunting_territory")
	if not territory is Dictionary:
		var destinations: Array=entry.get("destinations",[])
		territory=destinations[0].territory if not destinations.is_empty() else {}
	return MAP_TRAVEL._strip_tags(str(territory.get("Name","")))

func _entry(schedule_id: int) -> Dictionary:
	if not _grounds.is_empty():return _grounds.get(schedule_id,{})
	for entry: Dictionary in _entries():
		if int(entry.schedule.ID)==schedule_id:return entry
	return {}

## The existing assessment for a ground's first landing.
func _assess(entry: Dictionary) -> Dictionary:
	var owner: Object=world()
	var destinations: Array=entry.get("destinations",[])
	if owner==null or destinations.is_empty():return {"ok":false,"reason":"도착 지역 없음"}
	return owner.call("auto_hunting_movement_assessment",int(entry.schedule.ID),int(destinations[0].link.ID))

func _spec() -> Dictionary:
	if _report_open:return {"Btn_Close":{"activate":_close_requested}}
	var spec: Dictionary={}
	var option: bool=tab=="option" and option_layout().get("ok",false)
	for name: String in ["Fx_Img_BG_Particle","Btn_Registration","Btn_NoConnection","Schedule_Popup_Registration","Btn_Play/Label_NoConnection",
		"Nd_Category","Btn_Help","Nd_Hunt/Label","Nd_Time","Btn_Sort","Label_SpecialNotice"]:
		if not (option and name=="Btn_Help"):spec[name]={"exclude":true}
	spec["Btn_ScheduleReport"]={"activate":_open_report,"visible":true} if _has_report() else {"exclude":true}
	spec["Nd_TopMenu/Btn_Close"]={"activate":Callable(self,"_close_requested")}
	spec["Nd_TabMenu/Btn_Hunt_On"]={"visible":not option}
	spec["Nd_TabMenu/Btn_Hunt_Off"]={"visible":option,"activate":Callable(self,"_tab").bind("hunt")}
	spec["Nd_TabMenu/Btn_Option_On"]={"visible":option}
	spec["Nd_TabMenu/Btn_Option_Off"]={"visible":not option,"activate":Callable(self,"_options")}
	if option:
		spec.merge(_option_spec(),true)
		return spec
	spec["Schedule_Tap_Option"]={"exclude":true}
	if _editor:
		_presets=_read_presets()
		for number: int in [1,2,3]:
			var path: String="Nd_Menu/Btn_%dSet_" % number
			var active: bool=int(_presets.active)==number
			spec[path+"Normal"]={"visible":not active,"activate":_switch_set.bind(number)}
			spec[path+"Checked"]={"visible":active,"activate":_switch_set.bind(number)}
		spec["Nd_Hunt/Btn_Reset"]={"activate":_review_edit.bind("reset",-1)}
		spec["Nd_Hunt/Btn_Delete"]={"activate":_remove_selected}
		for button: String in ["Btn_Reset","Btn_Delete"]:
			spec[button+"/Disabled"]={"visible":false}
			spec[button+"/Normal"]={"visible":true}
	else:
		for path: String in ["Nd_Hunt/ListView_Schedule","Sp_Title_ScheduleList","Label_Title_ScheduleList","Nd_Menu","Btn_Reset","Btn_Delete"]:
			spec[path]={"exclude":true}
	for id: int in PANELS:
		var on: bool=id==category
		spec["ListView_Button/"+PANELS[id]+"/Btn_Normal"]={"visible":not on,"activate":Callable(self,"_category").bind(id)}
		spec["ListView_Button/"+PANELS[id]+"/Btn_Pressed"]={"visible":on,"activate":Callable(self,"_category").bind(id)}
	# 스케줄 시작 / 중지: AUTO off with a usable ground / AUTO on.
	var auto: bool=_running()
	var chosen: int=-1 if auto else _start_ground()
	var usable: bool=chosen>=0 and bool(_assess(_entry(chosen)).get("ok",false))
	spec["Btn_Play/Btn_Disabled"]={"visible":not auto and not usable,"activate":Callable(self,"_start")}
	spec["Btn_Play/Btn_Start"]={"visible":not auto and usable,"activate":Callable(self,"_start")}
	spec["Btn_Play/Btn_Stop"]={"visible":auto,"activate":Callable(self,"_stop")}
	return spec

func _fill(root: Node2D, out: Dictionary) -> Dictionary:
	if _report_open:return _fill_report(root,out)
	if tab=="option" and option_layout().get("ok",false):
		var shown: Dictionary={}
		var state: Dictionary=_option_states()
		for name: String in state:shown[name]=OPTION.shown(state[name])
		return {"ok":true,"tab":"option","options":shown,"percent":int(state.get("save_life",{}).get("percent",0))}
	var rows: Array=[]
	for entry: Dictionary in _grounds.values():
		if int(entry.category.ID)!=category or not ROWS.has(category):continue
		var id: int=int(entry.schedule.ID)
		rows.append(_row(entry,id))
	if _editor:
		var saved: Array=[]
		for id: int in _active_ids(_presets):
			var entry: Dictionary=_entry(id)
			if entry.is_empty():return _fail("source_schedule_unknown_saved_ground")
			saved.append(_row(entry,id,saved.size()+1))
		if not saved.is_empty():
			var right: Dictionary=_virtual_list(root,out,"Nd_Hunt/ListView_Schedule",saved,_row_geometry(saved[0].member).size,_build_row)
			if not right.get("ok",false):return right
	# 아덴 필드 lists about 50 grounds and every tap restages the window:
	# only the rows in and next to the view are built (523.1316: 1.28 s per
	# open on the phone with every row built), the rest as the list scrolls.
	var listed: Dictionary=_virtual_list(root,out,"Nd_Hunt/ListView_Hunt",rows,_row_geometry(ROWS[category]).size if ROWS.has(category) else Vector2.ZERO,_build_row) if not rows.is_empty() else {"ok":true,"mounted":0}
	if not listed.get("ok",false):return listed
	return {"ok":true,"category":category,"grounds":rows.size(),"mounted":int(listed.get("mounted",0)),"selected":selected}

# UI52 carries the three hunting rows, but no Schedule_List_Schedule.
# Reuse their original title/selection and show priority in place of cost.
func _row(entry: Dictionary,id: int,rank: int=0) -> Dictionary:
	var on: bool=id==selected
	var adena: bool=str(entry.currency.get("Name",""))=="Adena"
	var name: String=entry_name(entry)
	var gem: bool=int(entry.currency.get("ID",0))==MAP_TRAVEL.GEM and str(entry.currency.get("Name",""))=="Gem"
	return {"member":ROWS[int(entry.category.ID)],"gem":gem and rank==0,"spec":{"Panel/Panel_Normal":{"visible":true},"Panel/Panel_Disabled":{"visible":false},"Panel/Btn_CheckBox":{"visible":false},
			"Panel_Normal/Btn_Select":{"activate":_select_saved.bind(id) if rank>0 else _select.bind(id)},"Panel_Normal/Img_Check":{"visible":on},"Panel_Normal/Img_Bg":{"visible":false},
			"Panel_Normal/Nd_Title/ListView_Title/Label_Title":{"role":"source_text","text":name},"Panel_Normal/Nd_Title/ListView_Title/Panel_Badge":{"visible":false},
			"Panel_Normal/Label_NoConnection":{"visible":false},
			"Panel/Label_Pay":{"role":"source_text","text":"%d순위" % rank if rank>0 else _number(int(entry.teleport.get("TeleportCost",0)))},"Panel/Sp_Icn_Pay":{"visible":adena and rank==0}}}

func _build_row(row: Dictionary, key: String) -> Dictionary:
	var member: String=str(row.member)
	var out: Dictionary={}
	var built: Dictionary=_scene_of(member,row.spec,out,key)
	if not built.get("ok",false):return built
	built["origin"]=_row_geometry(member).origin
	if row.get("gem",false):_show_gem(built.scene,out)
	return built

## The rows author the adena coin only (Sp_Icn_Pay, Com_Icn_Adena 32 px at
## 0.7). A 다이아 ground shows the original Com_Icn_Gem (the picture of the map
## teleport's 하딘 prices) at that place. Its size is a TWILIGHT choice (user
## approved, 2026-12-23): the gem looks as wide as the coin. The coin fills its
## 22.4 px; the gem fills about 1/1.6 of its picture, the rest is its soft glow.
## Without the picture the row keeps its price alone.
const GEM_ICON={"path":"Com_Icn_Gem.png","plistFile":"UI_Resource/Atlas_Common.plist","resourceType":1}
const PAY_ICON_PX: float=32.0*0.7*1.6
const SourceMaterial=preload("res://scripts/ui/original_ui/source_material.gd")

func _show_gem(scene: Node2D, out: Dictionary) -> void:
	var at: Dictionary=_locate(scene,out,"Panel/Sp_Icn_Pay")
	var coin: Variant=at.player.source_nodes.get(at.offset) if at.get("ok",false) else null
	var texture: Texture2D=_pack.texture(GEM_ICON,true) if coin is Node2D else null
	if texture==null:return
	var gem:=Sprite2D.new()
	gem.name="SchedulePayGem"
	gem.texture=texture
	gem.material=SourceMaterial.original_default(texture)
	gem.position=(coin as Node2D).position
	gem.scale=Vector2.ONE*(PAY_ICON_PX/maxf(texture.get_width(),texture.get_height()))
	(coin as Node2D).add_sibling(gem)

## UI52 has the authored button but not necessarily its popup or row. Do
## not make either a requirement for opening the hunt and option tabs.
const EXTRA=preload("res://scripts/ui/original_ui/source_selected_scene_records.gd")
const REPORT_SPANS={
	REPORT:[156858789,36749,"bf135813e3a29e12080d492e1a50b46b50d6dd7a11b15558e75e7dd9c38ff84b"],
	REPORT_ROW:[156572703,20164,"303fe96f16d03e89fe39ca0b47d44ce926544f9a1ca5fe3b2b21ceafdf64fd89"],
}
var _report_pack: RefCounted
var _report_checked:=false

func _pack_for(member: String) -> RefCounted:
	if _report_pack!=null and member in [REPORT,REPORT_ROW]:return _report_pack
	return _pack

func _has_report() -> bool:
	if _pack==null or maintenance()==null or not maintenance().has_method("schedule_report_arrived"):return false
	var scenes: Dictionary=_pack.manifest.get("scenes",{})
	if scenes.has(REPORT) and scenes.has(REPORT_ROW):return true
	if not _report_checked:
		_report_checked=true
		_report_pack=EXTRA.selected(_pack,REPORT_SPANS,{REPORT_ROW:[1904]})
	return _report_pack!=null

func _open_report() -> Dictionary:
	if not _has_report() or not is_open() or _report_open:return _fail("schedule_report_unavailable")
	_report_open=true
	var result: Dictionary=_stage()
	if not result.get("ok",false):
		_report_open=false
		_stage()
	return result

func _close_requested() -> Dictionary:
	if not _report_open:return super._close_requested()
	_report_open=false
	return _stage()

func _fill_report(root: Node2D,out: Dictionary) -> Dictionary:
	var journal=maintenance().schedule_report
	var labels: Dictionary=journal.labels()
	var rows: Array=[]
	var last_day: String=""
	var separator: String=""
	for event: Dictionary in journal.events:
		var title: String=labels.get(event.kind,"")
		if title.is_empty():continue
		# Calendar timestamps in Korea time, not the daily 05:00 reset.
		var when: Dictionary=Time.get_datetime_dict_from_unix_time(int(event.at)+9*3600)
		var day: String="%04d-%02d-%02d" % [when.year,when.month,when.day]
		if last_day!="" and day!=last_day:
			rows.append({"spec":{"Panel_List":{"exclude":true},"Panel_Day":{"visible":true},
				"Panel_Day/Label_Time":{"role":"source_text","text":separator}}})
		last_day=day
		separator="%04d년 %02d월 %02d일 %s" % [when.year,when.month,when.day,"일월화수목금토"[when.weekday]]
		var money: int=event.adena
		rows.append({"coin":money!=0,"spec":{"Panel_Day":{"exclude":true},
			"Panel_List/Label_Time":{"role":"source_text","text":"%s %02d:%02d" % [day,when.hour,when.minute]},
			"Panel_List/Label_Place":{"role":"source_text","text":event.place},
			"Panel_List/Label_Play":{"role":"source_text","text":title},
			"Panel_List/Label_Item":{"role":"source_text","text":_number(money) if money!=0 else "","visible":money!=0},
			"Panel_List/Sp_Item":{"role":"source_asset_slot","visible":false}}})
	if rows.is_empty():return {"ok":true,"mounted":0}
	return _virtual_list(root,out,"ListView",rows,_row_geometry(REPORT_ROW).size,_build_report_row)

func _build_report_row(row: Dictionary,key: String) -> Dictionary:
	var out: Dictionary={}
	var result: Dictionary=_scene_of(REPORT_ROW,row.spec,out,key)
	if not result.ok:return result
	result.origin=_row_geometry(REPORT_ROW).origin
	if row.get("coin",false):
		# Sp_Item's design placeholder is Hud_BlessPoint. Use the same
		# original atlas frame as the hunt row's Adena payment instead.
		var at: Dictionary=_locate(result.scene,out,"Panel_List/Sp_Item")
		var icon: Dictionary={"path":"Com_Icn_Adena.png","plistFile":"UI_Resource/Atlas_Common.plist","resourceType":1}
		var texture: Texture2D=_pack.texture(icon,true)
		var picture: Dictionary={"ok":true,"texture":texture,"status":"original_ui_pack_atlas_frame",
			"provenance":{"member":{"path":"UI/UI_Resource/Atlas_Common.png","format":"PNG",
			"atlas":"UI/UI_Resource/Atlas_Common.plist","frame":icon.path},"pack_manifest_sha256":str(_pack.manifest_sha256)}}
		if not at.ok or texture==null or not _show_picture(at.player,at.offset,picture):
			result.scene.free()
			return _fail("schedule_report_original_coin_missing")
	return result

## --- Actions ------------------------------------------------------------------

func _category(id: int) -> Dictionary:
	if _dragged():return {"ok":true,"ignored_after_drag":true}
	if id==category:return {"ok":true,"same":true}
	category=id
	selected=-1
	return _stage()

func _select(schedule_id: int) -> Dictionary:
	if _dragged():return {"ok":true,"ignored_after_drag":true}
	if _editor and selected==schedule_id and not _active_ids(_presets).has(schedule_id):
		return _review_edit("add",schedule_id)
	selected=schedule_id
	var assessed: Dictionary=_assess(_entry(schedule_id))
	var reason: String=str(assessed.get("reason","이동 조건 확인 중"))
	if _editor and not _running() and not _active_ids(_presets).has(schedule_id):
		reason+=" · 한 번 더 눌러 추가"
	_message(reason)
	return _stage()

func _running() -> bool:
	var host: Object=maintenance()
	return host!=null and host.schedule_edit_locked()

func _read_presets() -> Dictionary:
	var data: Dictionary=maintenance().schedule_settings().get("presets",{"active":1,"lists":[[],[],[]]})
	# JSON numbers return as floats. Keep the identity in the same domain
	# as AutoScheduleLandTeleport, including across reloads.
	for ids: Array in data.lists:
		for i in ids.size():ids[i]=int(ids[i])
	data.active=int(data.active)
	return data

static func _active_ids(data: Dictionary) -> Array:
	return data.lists[int(data.active)-1]

func _refuse_edit(reason: String) -> Dictionary:
	_message(reason)
	return {"ok":false,"reason":reason}

func _commit_edit(before: Dictionary,after: Dictionary) -> Dictionary:
	if not is_open() or not _editor or tab!="hunt":return _fail("source_schedule_editor_closed")
	if _running():return _refuse_edit("스케줄 진행 중에는 목록을 바꿀 수 없습니다")
	if before!=_read_presets() or not SCHEDULE.valid_presets(after):
		return _refuse_edit("스케줄 목록을 다시 확인하세요")
	var host: Object=maintenance()
	var schedule: Dictionary=host.schedule_settings()
	schedule.presets=after
	if not host.schedule_save(schedule):return _refuse_edit("스케줄 저장 실패 · 이전 설정 보존")
	selected=-1
	return _stage()

func _switch_set(number: int) -> Dictionary:
	if _dragged() or number==_presets.active:return {"ok":true}
	var next: Dictionary=_presets.duplicate(true)
	next.active=number
	return _commit_edit(_presets,next)

func _select_saved(id: int) -> Dictionary:
	if _dragged():return {"ok":true,"ignored_after_drag":true}
	selected=id
	return _stage()

func _remove_selected() -> Dictionary:
	return _review_edit("remove",selected)

func _review_edit(action: String,id: int) -> Dictionary:
	if _dragged():return {"ok":true,"ignored_after_drag":true}
	if _running():return _refuse_edit("스케줄 진행 중에는 목록을 바꿀 수 없습니다")
	var before: Dictionary=_presets
	var next: Dictionary=before.duplicate(true)
	var ids: Array=_active_ids(next)
	var body: String
	match action:
		"add":
			if ids.has(id) or _entry(id).is_empty():return _fail("source_schedule_invalid_add")
			if ids.size()>=SCHEDULE.MANUAL_SLOTS:return _refuse_edit("스케줄 목록이 가득 찼습니다")
			ids.append(id)
			body="%s 추가" % entry_name(_entry(id))
		"remove":
			if not ids.has(id):return _refuse_edit("제거할 사냥터를 선택하세요")
			ids.erase(id)
			body="%s 제거" % entry_name(_entry(id))
		"reset":
			if ids.is_empty():return _refuse_edit("등록된 사냥터가 없습니다")
			ids.clear()
			body="사냥터 목록 초기화"
		_:return _fail("source_schedule_edit_unknown")
	var origin: int=_scene.get_instance_id()
	FeatureReview.request(hud(),"스케줄 리스트","%dSET · %s" % [before.active,body],"확인",func(_count: int) -> void:
		if is_open() and _scene.get_instance_id()==origin:_commit_edit(before,next))
	return {"ok":true,"review":action}

## 스케줄 시작: the existing movement (cost confirmation, world checks and
## save) to the selected ground, then AUTO on.
## The 2025-06-18 notice is for explicit Start and zero stock only.
## Read the registered keys here, never the shop, ordinary AUTO or hunt tick.
func _empty_supplies() -> Array:
	var service:=maintenance()
	if service==null or not service.has_method("schedule_owned"):return []
	var settings: Dictionary=service.schedule_settings()
	if not settings.get("buy_first",false):return []
	var missing: Array=[]
	for item: Dictionary in settings.get("buy_list",[]):
		var key:=str(item.get("key",""))
		if not key.is_empty() and service.schedule_owned(key)==0:missing.append(item.duplicate())
	return missing

## The ground 스케줄 시작 goes to: the tapped one, else the first of the active
## list that may be hunted now (its first one shows why when none may).
func _start_ground() -> int:
	if selected>=0 or not _editor:return selected
	var ids: Array=_active_ids(_presets)
	if ids.is_empty():return -1
	return int(maintenance().schedule_next_ground().get("id",ids[0]))

## The start review's lines about the route: no HP potion (UITextData 43941),
## the grounds that follow and the original cost notices.
func _route_lines(host: Object,chosen: int,no_potion: bool) -> Array[String]:
	var lines: Array[String]=[]
	if no_potion:lines.append(host.ui_text(43941,"체력 회복제 보유 개수가 0입니다. 이대로 스케줄을 시작하시겠습니까?"))
	var following: Array=host.schedule_list().filter(func(id: Variant) -> bool:return int(id)!=chosen)
	if following.is_empty():return lines
	lines.append("이용 시간이 끝나면 스케줄 리스트의 사냥터 %d곳을 순위대로 이어서 진행합니다." % following.size())
	var notices: Array[String]=[SCHEDULE.schedule_text("SCHEDULE_POPUP_HELP\\LISTVIEW\\PANEL_COST\\LABEL_2").trim_prefix("2. ")]
	if following.any(func(id: Variant) -> bool:return str(_entry(int(id)).get("currency",{}).get("Name",""))=="Gem"):
		notices.append(SCHEDULE.schedule_text("SCHEDULE_POPUP_REGISTRATION\\ND_POPUP\\ND_NOTICE\\LABEL_NOTICE").replace("\r",""))
	lines.append_array(notices.filter(func(text: String) -> bool:return not text.is_empty()))
	return lines

func _start() -> Dictionary:
	if _dragged():return {"ok":true,"ignored_after_drag":true}
	if _running():return _fail("source_schedule_already_running")
	var tapped: int=selected
	var entry: Dictionary=_entry(_start_ground())
	if entry.is_empty():
		_message("사냥터를 선택하세요")
		return {"ok":false}
	var assessed: Dictionary=_assess(entry)
	var reviewed_scene: Node2D=_scene
	if assessed.get("code")=="LOCAL_POLICY_DISABLED" and int(entry.destinations[0].land.ID)==4 and world().call("current523_aden_source_active"):
		# UI52 replaces the old settings panel. Keep opt-in explicit and
		# separate from the subsequent paid move confirmation.
		FeatureReview.request(hud(),"스케줄 이동 설정","현재 아덴 안에서 사냥터로 이동할 수 있도록 자체 이동 사용을 켤까요? 지금은 이동하거나 비용을 차감하지 않습니다.","사용",func(_count: int) -> void:
			if not is_open() or _scene!=reviewed_scene or _running():return
			var settings: Dictionary=world().call("auto_hunting_local_settings")
			settings.enabled=true
			var result: Dictionary=world().call("auto_hunting_set_local_settings",settings)
			_message("이동 설정을 켰습니다. 사냥터를 확인하고 시작하세요." if result.ok else str(result.reason))
			_stage())
		return {"ok":true,"quoted":"enable_local_policy"}
	if not assessed.get("ok",false):
		_message(str(assessed.get("reason","이동할 수 없습니다")))
		return {"ok":false}
	var route: Object=maintenance()
	if route!=null and not route.has_method("schedule_begin"):route=null
	var category_id: int=int(entry.category.ID)
	var problem: String=route.schedule_start_problem(category_id) if route!=null else ""
	if not problem.is_empty():
		_message(problem)
		return {"ok":false,"reason":problem}
	var owner: Object=hud()
	if owner==null or not owner.has_method("confirm_action"):return _fail("source_schedule_window_confirmation_unavailable")
	var schedule_id: int=int(entry.schedule.ID)
	var link_id: int=int(entry.destinations[0].link.ID)
	var cost: String="%s %s" % [_number(int(entry.teleport.get("TeleportCost",0))),"아데나" if str(entry.currency.get("Name",""))=="Adena" else "다이아"]
	var missing:=_empty_supplies()
	var title: String="스케줄 시작"
	var message: String="%s\n이동 비용 %s · 도착 후 AUTO 시작" % [entry_name(entry),cost]
	if not missing.is_empty():
		# Original UIText 43931 continues with a town detour. The local
		# purchase needs none: schedule_begin buys before the teleport.
		var source=preload("res://scripts/resources/current523_definition_rows.gd")
		title=str(source.row("UITextData_Korean",43951).get("Description","아이템 부족"))
		message="자동 구매 설정 아이템 중 보유 개수 0인 항목이 %d개 있습니다.\n%s\n소모품 보충은 자동 구매 설정에 따릅니다." % [missing.size(),message]
	var no_potion: bool=route!=null and not route.schedule_has_potion()
	if route!=null:message="\n".join([message]+_route_lines(route,schedule_id,no_potion))
	FeatureReview.request(owner,title,message,"시작",func(_count: int) -> void:
		if _scene!=reviewed_scene or selected!=tapped or _running():return
		if _empty_supplies()!=missing:
			_message("보유 소모품이 바뀌었습니다. 다시 시작하세요.")
			return
		var host: Object=maintenance() if _has_report() else null
		var departure: String=host.schedule_report_place() if host!=null else ""
		var begun: Dictionary=route.schedule_begin(category_id,no_potion) if route!=null else {"ok":true}
		if not begun.get("ok",false):
			_message(str(begun.get("reason","")))
			if is_open():_stage()
			return
		var before: int=int(world().gold) if host!=null else 0
		var moved: Dictionary=world().call("auto_hunting_move",schedule_id,link_id)
		if moved.get("ok",false) and host!=null:
			host.schedule_report_arrived(departure,MAP_TRAVEL._strip_tags(entry_name(entry)),moved,before-int(world().gold))
		_message(str(moved.get("reason","이동 결과 확인 실패")))
		if moved.get("ok",false) and not _auto_on() and owner.has_signal("auto_pressed"):owner.emit_signal("auto_pressed")
		if route!=null:route.schedule_begun(moved.get("ok",false) and _auto_on())
		elif moved.get("ok",false) and _auto_on() and maintenance()!=null:maintenance().schedule_started=true
		if is_open():_stage())
	return {"ok":true,"quoted":"auto_hunting_move","schedule":schedule_id}

func _stop() -> Dictionary:
	var owner: Object=hud()
	if _auto_on() and owner!=null and owner.has_signal("auto_pressed"):owner.emit_signal("auto_pressed")
	elif _running() and maintenance().has_method("schedule_stop"):maintenance().schedule_stop()
	return _stage()

## 옵션: the original option tab when the pack has its layout, else the
## existing 자동사냥 panel.
func _options() -> Dictionary:
	if _dragged():return {"ok":true,"ignored_after_drag":true}
	if option_layout().get("ok",false):return _tab("option")
	return _route("open_macro_info")

func _tab(next: String) -> Dictionary:
	if _dragged():return {"ok":true,"ignored_after_drag":true}
	if next==tab:return {"ok":true,"same":true}
	tab=next
	return _stage()

## --- 옵션 tab (Schedule_Tap_Option) ---------------------------------------------

## The option tab's original widgets (source_schedule_option_bindings
## resolve), read once per pack; {ok:false} without the pack or its layout.
func option_layout() -> Dictionary:
	if _pack==null:return _fail("source_schedule_option_pack_unavailable")
	if _option_layout_pack==_pack.get_instance_id() and not _option_layout.is_empty():return _option_layout
	_option_layout_pack=_pack.get_instance_id()
	var reads: Dictionary={}
	var tabs: Dictionary=OPTION.locate_tabs(StageReads.node_tree(_pack,ROOT,reads))
	if not tabs.get("ok",false):
		_option_layout=tabs
		return _option_layout
	var member: String=str(tabs.option.member)
	if not _pack.manifest.get("scenes",{}).has(member):
		_option_layout=_fail("source_schedule_option_member_missing")
		return _option_layout
	_option_layout=OPTION.resolve(StageReads.node_tree(_pack,member,reads),member)
	_option_layout["tabs"]=tabs
	return _option_layout

## The existing schedule host (world.inventory_automation.maintenance).
func maintenance() -> Object:
	var owner: Object=world()
	var service: Variant=owner.get("inventory_automation") if owner!=null else null
	var host: Variant=service.get("maintenance") if service is Object else null
	return host if host is Object and (host as Object).has_method("schedule_set_options") else null

func _option_states() -> Dictionary:
	var host: Object=maintenance()
	return OPTION.states(host) if host!=null else {}

func _option_spec() -> Dictionary:
	var layout: Dictionary=option_layout()
	var tabs: Dictionary=layout.tabs
	var spec: Dictionary={}
	# The hunt tab's own widgets are not shown under the option tab.
	if not (tabs.hunt as Dictionary).is_empty():spec[str(tabs.hunt.name)]={"exclude":true}
	else:spec["Nd_Hunt"]={"visible":false}
	spec["ListView_Button"]={"visible":false}
	spec["Btn_Play"]={"visible":false}
	spec["Btn_Help"]={"activate":Callable(self,"_option_help")}
	var base: String=str(tabs.option.name)+"/"
	spec[str(tabs.option.name)]={"visible":true}
	spec.merge(OPTION.spec(layout,_option_states(),base,self,SCHEDULE.option_texts()),true)
	return spec

## SCHEDULE_OPTION_TAB records (one per panel) of the option tab.
func option_report() -> Array:
	var layout: Dictionary=option_layout()
	return OPTION.describe(layout,_option_states(),SCHEDULE.option_texts()) if layout.get("ok",false) else []

## The authored Slider percent of PANEL_AUTOTELEPORT, else the default.
func _start_percent() -> int:
	var entry: Dictionary=option_layout().get("panels",{}).get("save_life",{})
	var authored: float=float(entry.get("slider_percent",-1.0))
	return int(round(authored)) if authored>=1.0 else OPTION.DEFAULT_PERCENT

func _option_done(result: Dictionary) -> Dictionary:
	if not result.get("ok",false):_message(str(result.get("reason","설정할 수 없습니다")))
	if is_open():_stage()
	return result

func _option_toggle(option: String) -> Dictionary:
	if _dragged():return {"ok":true,"ignored_after_drag":true}
	var host: Object=maintenance()
	if host==null:return _option_done({"ok":false,"reason":"스케줄 설정을 사용할 수 없습니다"})
	return _option_done(OPTION.toggle(host,option,_start_percent()))

## A tap on an unavailable option: its reason (the original disabled label
## where the pack has one).
func _option_refused(option: String) -> Dictionary:
	if _dragged():return {"ok":true,"ignored_after_drag":true}
	var reason: String=str(_option_states().get(option,{}).get("reason",""))
	_message(reason if not reason.is_empty() else "사용할 수 없습니다")
	return {"ok":false,"reason":reason}

func _option_percent(percent: float) -> void:
	var host: Object=maintenance()
	if host!=null:_option_done(OPTION.set_percent(host,int(round(percent))))

func _option_slider_refused(_percent: float) -> void:
	_option_refused("save_life")
	if is_open():_stage()

func _option_step(delta: int) -> Dictionary:
	if _dragged():return {"ok":true,"ignored_after_drag":true}
	var host: Object=maintenance()
	if host==null:return _option_done({"ok":false,"reason":"스케줄 설정을 사용할 수 없습니다"})
	return _option_done(OPTION.step_percent(host,delta))

## The original Schedule_Tooltip (its help page) with its original texts;
## the original help text as a message when the pack has no tooltip.
func _option_help() -> Dictionary:
	if _dragged():return {"ok":true,"ignored_after_drag":true}
	var texts: Dictionary={}
	if _pack!=null and _pack.manifest.get("scenes",{}).has(TOOLTIP):
		texts=OPTION.original_texts(StageReads.node_tree(_pack,TOOLTIP,{}),TOOLTIP,SCHEDULE.option_texts())
	var shown: Dictionary=_open_help(TOOLTIP,texts,OPTION.help_page())
	if not shown.get("handled",false):
		var help: String=SCHEDULE.option_label("help")
		if not help.is_empty():_message(help)
	return shown
