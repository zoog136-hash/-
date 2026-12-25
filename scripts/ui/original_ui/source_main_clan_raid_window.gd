extends "res://scripts/ui/original_ui/source_main_window_kit.gd"
## The original 523 혈맹 레이드 popup (Clan_Popup_Raid with Clan_List_Raid rows)
## over clan523_raid: each open raid with its original picture
## (ClanBossRaidView.MiniAssetID), 차원의 열쇠 cost and clan level, 포탈생성 for
## the selected one and the time left of the running one. Rules, key debit and
## saves stay in clan523_raid; 포기 and waiting rewards stay in 혈맹 관리.
const FeatureReview=preload("res://scripts/ui/original_ui/source_main_awakening_review.gd")
const RAID=preload("res://scripts/clan523/clan523_raid.gd")
const SOURCE=preload("res://scripts/resources/current523_definition_rows.gd")
const Images=preload("res://scripts/ui/source523_image_assets.gd")
const EXTRA=preload("res://scripts/ui/original_ui/source_selected_scene_records.gd")
const ROOT="UI/FloatingUi/Clan_Popup_Raid.csb"
const ROW="UI/FloatingUi/Clan_List_Raid.csb"
const SELECT="UI/FloatingUi/Fx_Memory_Select.csb"
## The rows are not in the main UI pack's scene list (complete 523 records).
const SPANS={
	ROW:[90145177,19931,"ec6b920bc40d199428ea8571fe7fbb9684e6c964575a12784c0a20dc6b94378d"],
	SELECT:[24678652,14869,"1d76632ac68c69442dfcde89d1246e4c3e8fb7c764e11837c0da25230feba00c"],
}
## Sprite_Location and Icon_Payment: placeholders the client fills.
const SLOT_OFFSETS=[5520,3220]
var selected: int=0
var _rows_pack: RefCounted

func _root_member() -> String:
	return ROOT

func _pack_for(member: String) -> RefCounted:
	return _rows_pack if _rows_pack!=null and member in SPANS else _pack

func configure(pack: RefCounted, hud: Node) -> Dictionary:
	var ready: Dictionary=super.configure(pack,hud)
	if not ready.get("ok",false):return ready
	_rows_pack=EXTRA.selected(pack,SPANS,{ROW:SLOT_OFFSETS})
	return ready if _rows_pack!=null else _fail("source_clan_raid_rows_missing")

func raid() -> Object:
	var service: Object=world().get("ai_users") if world()!=null else null
	return service.raid if service!=null else null

## The raids of this server group (a ServerLimitset raid never opens here).
static func open_raids() -> Array:
	return RAID.definition().get("raids",[]).filter(func(entry: Dictionary) -> bool:return str(entry.held).is_empty())

func open(parent: Node) -> Dictionary:
	if raid()==null or open_raids().is_empty():return _fail("source_clan_raid_unavailable")
	selected=0
	return open_window(parent)

func _spec() -> Dictionary:
	var running: bool=not raid().active().is_empty()
	var ready: bool=selected>0 and not running and not raid().cleared_this_week(selected)
	return {"Btn_Close":{"activate":_close_requested},"Fx_Popup_LeftUp":{"exclude":true},"Fx_Popup_RightBottom":{"exclude":true},
		"Btn_Portal":{"activate":_portal},"Btn_Portal/Normal":{"visible":ready},"Btn_Portal/Disabled":{"visible":not ready},
		"Nd_Time/Text_Time":{"role":"source_text","visible":running,"text":_time_left()}}

func _time_left() -> String:
	var run: Dictionary=raid().active()
	var left: int=maxi(0,int(run.get("deadline",0))-int(raid().now())) if not run.is_empty() else 0
	return "%d분 %02d초" % [left/60,left%60]

func _fill(root: Node2D,out: Dictionary) -> Dictionary:
	var clan: Object=world().get("clan523")
	var level: int=int(clan.level()) if clan!=null and clan.has_clan() else 0
	var running: int=int(raid().active().get("id",0))
	var raids: Array=open_raids()
	var rows: Array=[]
	for entry: Dictionary in raids:
		var id: int=int(entry.id)
		var locked: bool=level<int(entry.min_level)
		var cleared: bool=not locked and id!=running and raid().cleared_this_week(id)
		var on: bool=not locked and not cleared and (id==selected or id==running)
		rows.append({"member":ROW,"spec":{"Label_Title":{"role":"source_text","text":str(entry.name)},"Label_Cost":{"role":"source_text","text":"x%d" % int(entry.cost)},
			"Sp_Event":{"exclude":true},"Btn_Normal":{"visible":not on and not locked and not cleared,"activate":_select.bind(id)},"Btn_Pressed":{"visible":on,"activate":_select.bind(id)},
			"Btn_Disabled":{"visible":locked or cleared,"activate":_cleared.bind(id) if cleared else _locked.bind(int(entry.min_level))},"Btn_Disabled/Sp_Lock":{"visible":not cleared},
			"Btn_Disabled/Label_State":{"role":"source_text","text":"이번 주 클리어" if cleared else "혈맹레벨 %d필요" % int(entry.min_level)}}})
	var listed: Dictionary=_fill_list(root,out,"ListView",rows)
	if not listed.get("ok",false):return listed
	var pictures: int=0
	for index: int in raids.size():
		var asset: int=int(SOURCE.row("ClanBossRaidView",int(raids[index].id)).get("MiniAssetID",0))
		var at: Dictionary=_locate(listed.scenes[index],listed.outs[index],"Panel/Sprite_Location")
		if at.get("ok",false) and _show_picture(at.player,at.offset,Images.resolve_asset(asset)):pictures+=1
		var cost: Dictionary=_locate(listed.scenes[index],listed.outs[index],"Panel/Icon_Payment")
		if cost.get("ok",false):_show_item_icon(cost.player,cost.offset,Images.describe_item_class(int(raids[index].cost_item),str(raids[index].cost_name)))
		var glow: Dictionary=_locate(listed.scenes[index],listed.outs[index],"Btn_Pressed/Fx_Memory_Select")
		if glow.get("ok",false):
			var node: Node2D=glow.player.source_nodes[glow.offset]
			if node.has_meta("source_project_player"):node.get_meta("source_project_player").play("Fx_Select_Loop",true)
	if running>0:
		# Text_Time is authored just under the title's own line.
		var title: Dictionary=_locate(root,out,"Nd_Time/Text_Title")
		if title.get("ok",false):title.player.source_nodes[title.offset].position.y-=11.0
		var timer:=Timer.new()
		timer.wait_time=1.0
		timer.autostart=true
		timer.timeout.connect(_tick)
		root.add_child(timer)
	return {"ok":true,"raids":raids.size(),"pictures":pictures}

func _tick() -> void:
	if not is_open():return
	if raid().active().is_empty():
		_stage()
		return
	var label: Dictionary=_locate(_scene,_out,"Nd_Time/Text_Time")
	if label.get("ok",false):label.player.set_bound_text(label.offset,_time_left())

func _select(id: int) -> Dictionary:
	if _dragged():return {"ok":true,"ignored_after_drag":true}
	selected=id
	return _stage()

func _locked(level: int) -> Dictionary:
	if _dragged():return {"ok":true,"ignored_after_drag":true}
	_message("혈맹레벨 %d필요" % level)
	return {"ok":false}

## Cleared this week by a character of the account: when it opens again.
func _cleared(id: int) -> Dictionary:
	if _dragged():return {"ok":true,"ignored_after_drag":true}
	# The window was open when the new week began.
	if not raid().cleared_this_week(id):return _select(id)
	_message(raid().cleared_text(id))
	return {"ok":false}

func _portal() -> Dictionary:
	if not raid().active().is_empty():
		_message(_error_text(3441,"포탈이 존재합니다."))
		return {"ok":false}
	if selected<=0:return {"ok":false}
	var quote: Dictionary=raid().quote(selected)
	var entry: Dictionary=RAID.raid_row(selected)
	if not quote.get("ok",false):
		var lacking: bool=not quote.get("cleared",false) and not quote.get("busy",false) and RAID.key_count(world(),int(entry.cost_item))<int(entry.cost)
		_message(_error_text(3431,"차원의 열쇠가 부족합니다.") if lacking else str(quote.get("reason","")))
		return {"ok":false}
	FeatureReview.request(hud(),"혈맹 레이드","%s · %s %d개\n보스는 지금 있는 사냥터에 나타나며 %d분 안에 처치해야 합니다." % [str(entry.name),str(entry.cost_name),int(entry.cost),int(entry.time_limit)/60],"생성",_start.bind(selected))
	return {"ok":true,"review":selected}

func _start(_count: int,id: int) -> void:
	if not is_open():return
	_message(str(raid().start(id).get("reason","")))
	_stage()

static func _error_text(id: int,fallback: String) -> String:
	return RAID._error_text(id,fallback)
