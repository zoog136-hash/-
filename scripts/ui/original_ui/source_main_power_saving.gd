extends "res://scripts/ui/original_ui/source_main_window_kit.gd"
## The original 523 절전 모드 screen: UI/SleepModeScene.csb with SleepMode.csb
## (the dimmed loading picture, logo, character line, 지난 시간 / 위치 / 아데나 /
## 경험치, clock and battery, 획득 아이템, 절전모드 해제) and its return-scroll
## quick slot. power_saving_mode.gd owns entering, leaving, touches and the
## stopped world drawing; this file only mounts the authored nodes and keeps
## their values. A value is written only when it changed.
##
## The records are in the installed complete UI manifest, read by exact place
## and SHA-256 (source_power_saving_pack); nothing has to be added to a pack.
##
## Original tables behind it: ConstantData PowerSavingModeHPWarningPercent 20
## (Slot_Ani, the glow of the return slot: 추정 what the warning plays) and
## PowerSavingModeReturnScrollItemClassID 239 (the quick slot's item).
## PowerSavingModePosAnimationPrefix "Layout_Ani" has no clip in the 523
## scene, so the layout does not move.
##
## Left out, nothing of it exists offline: 채팅 / 신호 lists, 퍼플PC로 접속
## 전환, Wi-Fi and data sharing, the online event alarms (Nd_Dungeon), the
## server name. The battery shows only where the device tells it.
const ScreenPack=preload("res://scripts/ui/original_ui/source_power_saving_pack.gd")
const SourceImages=preload("res://scripts/ui/source523_image_assets.gd")
const Blend=preload("res://scripts/ui/original_ui/source_blend.gd")
const Materials=preload("res://scripts/ui/original_ui/source_material.gd")
const MenuBindings=preload("res://scripts/ui/original_ui/source_main_menu_bindings.gd")
const WeightRule=preload("res://scripts/combat/weight_penalty523.gd")
const Grade=preload("res://scripts/loot/current523_item_grade.gd")
const Blessing=preload("res://scripts/ui/original_ui/source_main_blessing_bindings.gd")
const UseText=preload("res://scripts/ui/use_refusal_text.gd")
const SOURCE=preload("res://scripts/resources/current523_definition_rows.gd")
const Classes=preload("res://scripts/lineagem_base508.gd")
const SCENE="UI/SleepModeScene.csb"
const SLOT_ROW="UI/SleepMode/SleepMode_Slot.csb"
const STATE_ROW="UI/SleepMode/SleepMode_List_Btn_State.csb"
const SPANS={
	"UI/SleepModeScene.csb":[168012616,12566,"f929ec41c53beb5a10e82deb7781cbc65b9e396fe35089ebd379c1a2fc26628c"],
	"UI/SleepMode/SleepMode.csb":[167545651,324711,"24722679a439fd1cbf450b02541e2f81158dace7facc0ac2006638463c6102ea"],
	"UI/SleepMode/SleepMode_Exp.csb":[167878877,6305,"0659260628eb86188ff12fec4f9eb0378ae362f5174b1615d842cab66d34a8d1"],
	"UI/SleepMode/SleepMode_RedBox.csb":[167870399,8444,"4d7a0fd14293092505a9edfd8d130d12bfb8b06741ea72f366d7a284acffc418"],
	"UI/SleepMode/SleepMode_Slot.csb":[168000544,12047,"d1aa1dbe11e8cac793ad5f3d6ababe2dfd48df4da462920abd31ba34866ff073"],
	"UI/SleepMode/SleepMode_Btn_Change.csb":[167885223,24337,"f9c532f1c7527bb42042f9daad08efffb591b98706c32b8c944e30af70355596"],
	"UI/SleepMode/SleepMode_Btn_MagicDoll.csb":[167909604,24340,"24ccc06b641af591260a8ce0cfb2f9897304bf0c8a57f0b5026ba595a86f8b1c"],
	"UI/SleepMode/SleepMode_Btn_HolyStuff.csb":[167933988,24349,"f33f945261247712f17358d5f24a017e4da6dc852b340686ada32371867d5df7"],
	"UI/SleepMode/SleepMode_List_Btn_State.csb":[167989234,11275,"6ad4818a1428b6aadfb44bb745e4e6803ff0436f59da64c6170acc9b7492d483"],
	"UI/SleepMode/SleepMode_Btn_Post.csb":[167958376,9353,"ea7e6a0c1e8415cdcd432cea7ebc053cb5c11ec3802275579ce2b21482cb4fab"],
	"UI/SleepMode/SleepMode_Btn_Quest.csb":[167967769,12029,"4efebfe67bd937e572818df9fe2b2bd9ee74c1217b172848f92902b1b5c8336f"],
	"UI/SleepMode/SleepMode_Btn_Trade.csb":[167979838,9351,"55c0fbced585573701634abff42819bf265b630cd6bb8363437c6a656662e2d1"],
	"UI/Main/Hud_Network.csb":[110609671,18625,"ebe35fd8ed420bec715f06ce698cdcdb59278a6d296c6c8f6e8a6b62ddf88ae6"],
}
const INFO="Nd_Hud01/Nd_Hud_Info/"
const GAIN="Nd_Hud02/"
const QUICK="Nd_Quick_Slot/Quick_Slot/"
const BATTERY="Network_Info/Nd_Battery"
const WARNING_PERCENT=[51582,"PowerSavingModeHPWarningPercent",20]
const SCROLL_CLASS=[51612,"PowerSavingModeReturnScrollItemClassID",239]
## UITextData [id, text when the table is not installed].
const ATTACKED=[UseText.TEXT_TABLE,42702,"[{0}] 님에게 공격을 당하고 있습니다."]
const AUTO_STOPPED=[UseText.TEXT_TABLE,44165,"자동 전투 중이 아닙니다"]
const DEATH_TEXT="사망"
const WEEKDAYS: Array[String]=["일요일","월요일","화요일","수요일","목요일","금요일","토요일"]
const CLASS_STEMS={1:"knight",2:"elf",3:"magician",4:"darkelf",5:"berserker",7:"warrior",8:"prince",34:"gunner",52:"darkknight",81:"saintpaladin",94:"reaper",111:"godthunder",142:"spellblade"}
## ItemClass.GradeID -> the frame of that colour (white, green, blue, red,
## purple, gold). 유일 (52) has no frame here.
const GRADE_NODES={1:"Item_Common",2:"Item_Rare",3:"Item_Unique",4:"Item_Legend",5:"Item_Epic",32:"Item_Myth"}
## The three round buttons: 변신 파견, 마법인형 탐험, 성물 수집 (UITextData
## 54001 / 54011 name their 사망 and 완료 states). Node -> [BuffCardDeckID,
## ConstantData id and name of the running limit, its 523 value].
const DISPATCHES={"SleepMode_Btn_Change":[1,[55304,"PolymorphExpeditionMaxCount",5]],"SleepMode_Btn_MagicDoll":[2,[51652,"MagicDollExpeditionMaxCount",5]],"SleepMode_Btn_HolyStuff":[98,[54332,"HolyStuffExpeditionMaxCount",5]]}
const SHORTCUTS: Array=[["UI/SleepMode/SleepMode_Btn_Post.csb","Btn_Post","post"],["UI/SleepMode/SleepMode_Btn_Quest.csb","Btn_Quest","quests"],["UI/SleepMode/SleepMode_Btn_Trade.csb","Btn_Trade","exchange"]]
## 추정: the authored list is one slot wide and centred; the newest kinds fill
## it from its centre up to this many.
const SHOWN_ITEMS: int=12
const SLOT_PITCH: float=75.0
## Shows a line about an attack of another player for this long.
const ATTACK_SECONDS: float=10.0
signal released
var _shown: Dictionary={}
var _items: Array[Node2D]=[]
var _shortcuts: Array=[]
var _states: Dictionary={}
var _items_revision: int=-1
var _warning: bool=false
var _attacked: bool=false
var _was_auto: bool=false
var _last_values: Dictionary={}

static func open_pack(base: RefCounted) -> RefCounted:
	return ScreenPack.for_screen(base,SPANS)

func _root_member() -> String:
	return SCENE

func _share_stage_records() -> bool:
	return true

func _root_position() -> Vector2:
	return Vector2.ZERO

func is_released() -> bool:
	return not is_open()

func _spec() -> Dictionary:
	var spec: Dictionary={
		"SleepMode/Nd_Dungeon":{"exclude":true},"SleepMode/Nd_ChatListView":{"exclude":true},"SleepMode/Btn_Chat":{"exclude":true},
		"SleepMode/Btn_Sleepmode_Purple":{"exclude":true},
		"Nd_Area/Hud_Dungeon_Time":{"exclude":true},"Network_Info/Nd_Network":{"exclude":true},"Network_Info/Nd_MobileDataShare":{"exclude":true},
		INFO+"Fx_Skill_CharInfo_MagicDoll_Halpas":{"exclude":true},INFO+"Text_Server":{"exclude":true},
		INFO+"Text_Link":{"exclude":true},INFO+"Img_Link":{"exclude":true},INFO+"Img_Class_Pvp":{"exclude":true},INFO+"LoadingBar_HP_Damage":{"exclude":true},
		INFO+"LoadingBar_HP_Weight":{"exclude":true},INFO+"LoadingBar_HP_Poison":{"exclude":true},INFO+"LoadingBar_HP/Nd_BurningHeart":{"exclude":true},
		INFO+"LoadingBar_HP/Nd_FairyGrace":{"exclude":true},INFO+"LoadingBar_MP/LoadingBar_MP_Weight":{"exclude":true},
		INFO+"Hud_AutoSlot/Fx_Slot_Debuff_Freeze":{"exclude":true},INFO+"Hud_AutoSlot/Nd_Effect_Skill_Click":{"exclude":true},INFO+"Hud_AutoSlot/Img_Option":{"exclude":true},
		INFO+"Hud_AutoSlot_0/Fx_Effect":{"exclude":true},INFO+"Hud_AutoSlot_0/Fx_Caution":{"exclude":true},INFO+"Hud_AutoSlot_0/Sp_Infinity":{"exclude":true},
		"Nd_Money/Btn_AlertOpen":{"exclude":true},
		"SleepMode/Pvp_RedBox_Info":{"visible":false},
		"SleepMode/Btn_Sleepmode_Off":{"activate":Callable(self,"_release")},
		"SleepMode/Nd_Item/ListView":{"exclude":true},
		INFO+"Hud_AutoSlot/Nd_AutoSlot/Sp_Skill_Icon":{"role":"source_asset_slot","visible":false},
		INFO+"Hud_AutoSlot/Nd_AutoSlot/Text_Inven_Amount":{"role":"source_text","text":""},
		INFO+"Hud_AutoSlot_0/Text_Inven_Amount":{"role":"source_text","text":""},
		INFO+"Nd_Icon_Inventory/Label_Percentage":{"role":"source_text","text":""},
		INFO+"Nd_Icon_Inventory/Label_Penalty":{"role":"source_text","text":"","visible":false,"input":Callable(self,"_ignore_input")},
		INFO+"LoadingBar_HP":{"role":"source_percent","percent":0.0},INFO+"Text_HP":{"role":"source_text","text":""},
		INFO+"LoadingBar_MP":{"role":"source_percent","percent":0.0},INFO+"Text_MP":{"role":"source_text","text":""},
		INFO+"Img_Class_Normal":{"visible":true},INFO+"Img_Class_Death":{"visible":false},
		INFO+"Text_AutoKill":{"role":"static_source_text","visible":false},INFO+"Text_Schedule":{"role":"static_source_text","visible":false},
		INFO+"Text_Death":{"role":"static_source_text","visible":false},
		INFO+"Text_Lv_Char":{"role":"source_text","text":""},INFO+"Text_Id":{"role":"source_text","text":""},
		GAIN+"Nd_Time_Info/Nd_Time/Text_Time":{"role":"source_text","text":""},
		GAIN+"Nd_Area_Info/Nd_Area/Text_MapName":{"role":"source_text","text":""},
		GAIN+"Nd_Money_Info":{"visible":false},GAIN+"Nd_Exp_Info":{"visible":false},
		GAIN+"Nd_Money_Info/Nd_Money/Text_Money":{"role":"source_text","text":""},
		GAIN+"Nd_Money_Info/Nd_Money_Hourly/Text_Money":{"role":"source_text","text":""},
		"SleepMode_Exp/Nd_Exp/Text_Exp":{"role":"source_text","text":""},
		GAIN+"Nd_Exp_Info/Nd_Exp_Hourly/Text_Exp":{"role":"source_text","text":""},
		"Nd_Hud03/Text_Time":{"role":"source_text","text":""},"Nd_Hud03/Text_Day":{"role":"source_text","text":""},
		"SleepMode/Nd_Info":{"visible":false},"Nd_Info/Text_Info":{"role":"source_text","text":""},
		"Nd_Info/Text_Info/Img_Death":{"visible":false},"Nd_Info/Text_Info/Img_Pvp":{"visible":false},"Nd_Info/Text_Info/Img_Info":{"visible":true},
		BATTERY:{"visible":false},
		"Nd_Quick_Slot/Fx_DummyNode":{"visible":false},
		QUICK+"Btn_Skill_Slot_1":{"activate":Callable(self,"_use_return_scroll")},
		QUICK+"Nd_Skill_1/Sp_IconSample":{"role":"source_asset_slot","visible":false},
		QUICK+"Nd_Skill_1/Text_Amount":{"role":"source_text","text":"0","visible":true},
	}
	for step: int in range(1,7):spec[BATTERY+"/Img_Battery_%02d" % step]={"visible":false}
	for stage: int in 5:spec[INFO+"Hud_AutoSlot_0/Sp_Icon_%d" % stage]={"visible":false}
	for stage: int in [3,4]:spec[INFO+"Hud_AutoSlot_0/Sp_Icon_%d/Fx_Bless" % stage]={"exclude":true}
	for name: String in DISPATCHES:
		spec[name+"/Nd/Button"]={"activate":Callable(self,"_leave_to").bind(name)}
		spec[name+"/Nd/Label"]={"role":"source_text","text":""}
		spec[name+"/Nd/ListView"]={"visible":false}
	if not _pack.holds(ScreenPack.LIGHTS):
		for part: String in ["LoadingBar_HP/Sp_FX_HP","LoadingBar_HP/Sp_Fx_End_HP","LoadingBar_MP/Sp_FX_MP","LoadingBar_MP/Sp_Fx_End_MP"]:spec[INFO+part]={"exclude":true}
	if not _pack.holds(ScreenPack.FONTS):spec[INFO+"Text_Lv_Char"]={"exclude":true}
	# As on the quick slots of the 스케줄 window: the slot's own extras stay out.
	for part: String in ["Nd_Wrong","Nd_Icon","Nd_Berserker","Nd_Count","Nd_Bullet","Nd_TimeClear","Nd_Effect_Skill_Click_1","Fx_Glow_01_4","Fx_Slot_Auto_Loop","Fx_Spot","Fx_Slot_Auto_Off","Fx_Slot_Auto_Up_Off","Sp_slot_select","Nd_Edit"]:
		spec[QUICK+part]={"exclude":true}
	return spec

func _fill(root: Node2D, out: Dictionary) -> Dictionary:
	_shown={}
	_items=[]
	_items_revision=-1
	_states={}
	_warning=false
	_attacked=false
	var body: Node2D=_project(root,out,"Scene/SleepMode")
	# The gauges' light and the 자동 전투 중 line are authored in this clip.
	if body!=null:body.play("Bar_Ani",true)
	var info: Dictionary=SourceImages.describe_item_class(_constant(SCROLL_CLASS))
	_icon(root,out,QUICK+"Nd_Skill_1/Sp_IconSample",info)
	var rows: Array=[]
	for row: Array in SHORTCUTS:
		rows.append({"member":row[0],"spec":{"Nd/"+row[1]:{"activate":Callable(self,"_leave_to").bind(row[2])},"Nd/Sp_New":{"visible":false},"Nd/Sp_Event":{"visible":false},"Nd/Img_Disabled":{"visible":false}}})
	var list: Dictionary=_fill_list(root,out,INFO+"ListView_Btn",rows,NAN,true)
	if not list.get("ok",false):return list
	_shortcuts=list.scenes
	_was_auto=_auto_on()
	return {"ok":true}

func _project(root: Node2D, out: Dictionary, suffix: String) -> Node2D:
	var node: Node=_node(root,out,suffix)
	var nested: Variant=node.get_meta("source_project_player") if node!=null and node.has_meta("source_project_player") else null
	return nested if nested is Node2D else null

func _node(root: Node2D, out: Dictionary, suffix: String) -> Node:
	var at: Dictionary=_locate(root,out,suffix)
	var node: Variant=at.player.source_nodes.get(at.offset) if at.get("ok",false) else null
	return node if is_instance_valid(node) else null

func _icon(root: Node2D, out: Dictionary, suffix: String, info: Dictionary) -> bool:
	var at: Dictionary=_locate(root,out,suffix)
	return at.get("ok",false) and _show_item_icon(at.player,at.offset,info)

## --- Values ------------------------------------------------------------------

## The value of an original constant, or the 523 value without the tables.
static func _constant(pin: Array) -> int:
	var row: Dictionary=SOURCE.row("ConstantData",int(pin[0])) if not SOURCE.not_installed() else {}
	return int(str(row.Value)) if row.get("Name")==pin[1] and str(row.get("Value","")).is_valid_int() else int(pin[2])

func _auto_on() -> bool:
	var player: Variant=world().get("player") if world()!=null else null
	return is_instance_valid(player) and player.get("auto_enabled")==true

static func elapsed_text(seconds: int) -> String:
	return "%02d시 %02d분 %02d초" % [seconds/3600,seconds/60%60,seconds%60]

static func day_text(now: Dictionary) -> String:
	return "%d월 %d일 %s %s" % [int(now.month),int(now.day),WEEKDAYS[int(now.weekday)%7],"오전" if int(now.hour)<12 else "오후"]

static func percent_text(amount: float, need: int) -> String:
	return "%+.5f%%" % (amount*100.0/float(maxi(1,need)))

static func gold_text(amount: int) -> String:
	return ("+" if amount>=0 else "")+_number(amount)

## What one hour at the rate so far would bring. Under a minute there is no
## rate yet.
static func hourly(amount: int, seconds: int) -> float:
	return float(amount)*3600.0/float(seconds) if seconds>=60 else 0.0

static func battery_step(percent: int) -> int:
	return clampi(ceili(float(percent)*6.0/100.0),1,6) if percent>=0 else 0

## `state`: {elapsed, battery, tally, attacker, attacked_age} of the mode.
func update(state: Dictionary) -> void:
	if not is_open():return
	var game: Object=world()
	var owner: Object=hud()
	if game==null or owner==null:return
	var hp: int=int(game.get("hp"))
	var player: Variant=game.get("player")
	# The sheet's maximum, as the HUD's own bars (a buff raises it).
	var values: Array=owner.get("_player_values")
	var max_hp: int=maxi(1,int(values[2]) if values.size()>4 else int(game.get("max_hp")))
	var max_mp: int=maxi(1,int(values[4]) if values.size()>4 else int(game.get("max_mp")))
	var dead: bool=hp<=0 or game.get("death_recovery").blocked()
	_percent(INFO+"LoadingBar_HP",float(hp)*100.0/max_hp)
	_text(INFO+"Text_HP","%d / %d" % [hp,max_hp])
	_percent(INFO+"LoadingBar_MP",float(game.get("mp"))*100.0/max_mp)
	_text(INFO+"Text_MP","%d / %d" % [int(game.get("mp")),max_mp])
	_text(INFO+"Text_Lv_Char",str(game.get("level")))
	# Without the level's own font the name line says it.
	_text(INFO+"Text_Id",("" if _pack.holds(ScreenPack.FONTS) else "Lv.%d " % int(game.get("level")))+str(game.get("character_display_name")))
	_class_pictures(Classes.source_class_id(str(game.get("job_class"))),dead)
	_weight(owner)
	_slots(owner)
	var auto: bool=is_instance_valid(player) and player.get("auto_enabled")==true
	var schedule: bool=_schedule_runs(game)
	_visible(INFO+"Text_AutoKill",auto and not dead)
	_visible(INFO+"Text_Schedule",schedule and not dead)
	_visible(INFO+"Text_Death",dead)
	_text(GAIN+"Nd_Time_Info/Nd_Time/Text_Time",elapsed_text(int(state.get("elapsed",0))))
	var place: Variant=owner.get("v20_map_name")
	_text(GAIN+"Nd_Area_Info/Nd_Area/Text_MapName",place.text if place is Label else "")
	_gains(state.get("tally",{}),int(state.get("elapsed",0)),int(game.get("exp_need")))
	var now: Dictionary=state.get("clock",Time.get_datetime_dict_from_system())
	_text("Nd_Hud03/Text_Time","%02d:%02d" % [int(now.hour),int(now.minute)])
	_text("Nd_Hud03/Text_Day",day_text(now))
	_battery(int(state.get("battery",-1)))
	_scroll_slot(game)
	_dispatches(game)
	_alarm(owner,state,dead,auto,hp*100<=max_hp*_constant(WARNING_PERCENT))
	_last_values=state

func _text(suffix: String, value: String) -> void:
	if _shown.get(suffix)==value:return
	_shown[suffix]=value
	var at: Dictionary=_locate(_scene,_out,suffix)
	if at.get("ok",false):at.player.set_bound_text(at.offset,value)

func _percent(suffix: String, value: float) -> void:
	var shown: float=clampf(value,0.0,100.0)
	if _shown.get(suffix)==shown:return
	_shown[suffix]=shown
	var at: Dictionary=_locate(_scene,_out,suffix)
	if at.get("ok",false):at.player.set_bound_percent(at.offset,shown)

func _visible(suffix: String, value: bool) -> void:
	var key: String="v|"+suffix
	if _shown.get(key)==value:return
	_shown[key]=value
	var at: Dictionary=_locate(_scene,_out,suffix)
	if at.get("ok",false):at.player.set_bound_visible(at.offset,value)

func _class_pictures(class_id: int, dead: bool) -> void:
	_visible(INFO+"Img_Class_Normal",not dead)
	_visible(INFO+"Img_Class_Death",dead)
	if _shown.get("class")==class_id:return
	_shown["class"]=class_id
	for part: Array in [["Img_Class_Normal","_On"],["Img_Class_Death",""]]:
		var node: Node=_node(_scene,_out,INFO+part[0])
		if node==null or not node.has_meta("source_sprite") or not node.has_meta("source_blend"):continue
		var texture: Texture2D=_pack.texture({"path":"Icn_A_%s%s.png" % [CLASS_STEMS.get(class_id,""),part[1]],"plistFile":"UI_Resource/Atlas_Icon.plist","resourceType":1},true)
		var material: ShaderMaterial=Blend.material(texture,node.get_meta("source_blend")) if texture!=null else null
		var sprite: Sprite2D=node.get_meta("source_sprite")
		# A class without its own picture shows none, never another class's.
		sprite.visible=material!=null
		if material==null:continue
		sprite.texture=texture
		sprite.material=material
		Materials.bind_display(sprite,node.get_meta("source_display_color",Color.WHITE))

func _weight(owner: Object) -> void:
	var sheet: Dictionary=owner.get("character_state")
	var carried: float=float(sheet.get("carried_points",sheet.get("current_weight",0)))
	var capacity: float=float(sheet.get("max_weight",sheet.get("carrying_capacity",0)))
	if capacity<=0.0:return
	var percent: int=int(MenuBindings.BagUnits.displayed_percent(carried,capacity))
	_text(INFO+"Nd_Icon_Inventory/Label_Percentage","%d%%" % percent)
	# As the top menu's own gauge and its two sentences.
	var penalty: Dictionary=MenuBindings.penalty_for(roundi(carried*1000000.0),roundi(capacity*1000000.0),sheet.get(WeightRule.FREE_KEY,false))
	if penalty.shown:_text(INFO+"Nd_Icon_Inventory/Label_Penalty",penalty.text)
	_visible(INFO+"Nd_Icon_Inventory/Label_Penalty",penalty.shown)
	if _shown.get("gauge")==percent:return
	_shown["gauge"]=percent
	var node: Node=_node(_scene,_out,INFO+"Nd_Icon_Inventory/Sp_Gauge")
	if node is Node2D:MenuBindings._apply_weight_fill(node,percent)

## The HP potion and 아인하사드의 축복 slots, as on the field.
func _slots(owner: Object) -> void:
	var count: Variant=owner.get("v20_potion_count")
	_text(INFO+"Hud_AutoSlot/Nd_AutoSlot/Text_Inven_Amount",count.text if count is Label else "")
	var potion: int=int(owner.get("_v20_potion_icon_shown"))
	if _shown.get("potion")!=potion:
		_shown["potion"]=potion
		var at: Dictionary=_locate(_scene,_out,INFO+"Hud_AutoSlot/Nd_AutoSlot/Sp_Skill_Icon")
		if at.get("ok",false):
			at.player.set_bound_visible(at.offset,false)
			if potion>0:_show_item_icon(at.player,at.offset,SourceImages.describe_item_class(potion))
	var blessing: Dictionary=Blessing.source_state(owner)
	_text(INFO+"Hud_AutoSlot_0/Text_Inven_Amount",str(blessing.amount) if blessing.get("ok",false) else "")
	for stage: int in 5:_visible(INFO+"Hud_AutoSlot_0/Sp_Icon_%d" % stage,blessing.get("stage",-1)==stage)

static func _schedule_runs(game: Object) -> bool:
	var automation: Variant=game.get("inventory_automation")
	var maintenance: Variant=automation.get("maintenance") if automation is Object else null
	if not maintenance is Object or not maintenance.has_method("schedule_settings"):return false
	var schedule: Dictionary=maintenance.schedule_settings()
	return schedule.get("enabled",false)==true and (str(schedule.get("phase","idle"))!="idle" or game.player.auto_enabled) and not maintenance.schedule_machine.paused

func _gains(tally: Dictionary, seconds: int, need: int) -> void:
	var known: bool=not tally.is_empty()
	_visible(GAIN+"Nd_Money_Info",known)
	_visible(GAIN+"Nd_Exp_Info",known)
	if not known:return
	var gold: int=int(tally.get("gold",0))
	var experience: int=int(tally.get("experience",0))
	_text(GAIN+"Nd_Money_Info/Nd_Money/Text_Money",gold_text(gold))
	_text(GAIN+"Nd_Money_Info/Nd_Money_Hourly/Text_Money",gold_text(int(hourly(gold,seconds))))
	_text("SleepMode_Exp/Nd_Exp/Text_Exp",percent_text(experience,need))
	_text(GAIN+"Nd_Exp_Info/Nd_Exp_Hourly/Text_Exp",percent_text(hourly(experience,seconds),need))
	if int(tally.get("revision",0))==_items_revision:return
	_items_revision=int(tally.get("revision",0))
	_fill_items(tally.get("items",[]))

## 획득 아이템: one original slot for each kind, the newest kinds last.
func _fill_items(items: Array) -> void:
	var rows: Array=items.slice(maxi(0,items.size()-SHOWN_ITEMS))
	if _shown.get("items")==rows:return
	_shown["items"]=rows.duplicate(true)
	for scene: Node2D in _items:
		if is_instance_valid(scene):
			scene.hide()
			scene.queue_free()
	_items=[]
	var host: Node=_node(_scene,_out,"SleepMode/Nd_Item")
	if not host is Node2D:return
	for index: int in rows.size():
		var built: Dictionary=_item_slot(rows[index])
		if not built.get("ok",false):continue
		var scene: Node2D=built.scene
		scene.scale=Vector2.ONE*0.95
		var left: Vector2=Vector2((float(index)-float(rows.size())*0.5)*SLOT_PITCH,-SLOT_PITCH*0.5)-_row_geometry(SLOT_ROW).origin
		scene.position=Vector2(left.x,-left.y)*0.95
		host.add_child(scene)
		_items.append(scene)

func _item_slot(row: Dictionary) -> Dictionary:
	var id: int=int(row.get("item_class_id",0))
	var quantity: int=int(row.get("quantity",0))
	var spec: Dictionary={"CommonSlot/Text_Amount":{"role":"source_text","text":str(quantity),"visible":quantity>1},
		"CommonSlot/Sp_IconSample":{"role":"source_asset_slot","visible":false},"CommonSlot/Nd_Collected":{"exclude":true},
		"CommonSlot/Btn_Probability":{"exclude":true},"CommonSlot/Btn_Detail":{"exclude":true},"CommonSlot/Btn":{"displaystate":false}}
	var grade: int=int(row.get("grade_id",Grade.grade_id(SOURCE.row("ItemClass",id).get("GradeID",-1)) if id>0 else -1))
	for value: int in GRADE_NODES:spec["Nd_Grade/"+GRADE_NODES[value]]={"visible":value==grade}
	var out: Dictionary={}
	var built: Dictionary=_scene_of(SLOT_ROW,spec,out)
	if not built.get("ok",false):return built
	# 다이아 comes without an ItemClass: the picture of the HUD's wallet.
	if id>0:_icon(built.scene,out,"CommonSlot/Sp_IconSample",SourceImages.describe_item_class(id,str(row.get("name",""))))
	elif str(row.get("name",""))=="다이아":_wallet_picture(_node(built.scene,out,"CommonSlot/Sp_IconSample"))
	return built

func _wallet_picture(node: Node) -> void:
	var texture: Texture2D=hud().original_main_ui_controller.wallet_diamond_texture()
	if node==null or texture==null:return
	var sprite: Sprite2D=node.get_meta("source_sprite")
	sprite.texture=texture
	sprite.material=Blend.material(texture,node.get_meta("source_blend"))
	sprite.position.y=-texture.get_height()
	(node.get_meta("source_origin") as Node2D).position=Vector2(-0.5,0.5)*texture.get_size()
	Materials.bind_display(sprite,node.get_meta("source_display_color",Color.WHITE))
	node.visible=true

func _battery(percent: int) -> void:
	var step: int=battery_step(percent)
	_visible(BATTERY,step>0)
	for index: int in range(1,7):_visible(BATTERY+"/Img_Battery_%02d" % index,index==step)

## --- 귀환 주문서 ---------------------------------------------------------------

func _maintenance() -> Object:
	var automation: Variant=world().get("inventory_automation") if world()!=null else null
	return automation.get("maintenance") if automation is Object else null

func _scroll_key() -> String:
	var owner: Object=_maintenance()
	return str(owner.schedule_scroll_key(_constant(SCROLL_CLASS))) if owner!=null else ""

func _scroll_slot(game: Object) -> void:
	var key: String=_scroll_key()
	_text(QUICK+"Nd_Skill_1/Text_Amount",str(int(game.get("inventory").get(key,0))) if not key.is_empty() else "0")

## The same use as from the bag. Hunting, the saved schedule and what the town
## does next are the existing owners'.
func _use_return_scroll() -> Dictionary:
	var key: String=_scroll_key()
	if key.is_empty() or world()==null:return {"ok":false,"code":"power_saving_return_scroll_missing"}
	hud().emit_signal("inventory_item_activated",key)
	return {"ok":true,"item":key}

## --- 파견 · 탐험 · 수집 ----------------------------------------------------------

## Running jobs of the limit, and how many stand dead or completed.
func _dispatches(game: Object) -> void:
	var runtime: Variant=game.get("expedition_local")
	var jobs: Array=runtime.state.get("jobs",[]) if runtime is Object else []
	for name: String in DISPATCHES:
		var deck: Array=DISPATCHES[name]
		var running: int=0
		var dead: int=0
		var completed: int=0
		for job: Dictionary in jobs:
			if int(job.get("deck_id",0))!=deck[0]:continue
			match str(job.get("status","")):
				"dead":dead+=1
				"completed":completed+=1
				_:running+=1
		_text(name+"/Nd/Label","%d/%d" % [running,_constant(deck[1])])
		if _states.get(name)==[dead,completed]:continue
		_states[name]=[dead,completed]
		_visible(name+"/Nd/ListView",dead+completed>0)
		var button: Node2D=_project(_scene,_out,"SleepMode/"+name)
		if button!=null:button.play("Active_Loop" if dead+completed>0 else "Non",dead+completed>0)
		_state_row(name,dead,completed)

## SleepMode_List_Btn_State: the 사망 / 완료 mark with its count. 추정: the
## list is one row wide, so completed ones wait behind the dead ones.
func _state_row(name: String, dead: int, completed: int) -> void:
	var list: Dictionary=_list(_scene,_out,name+"/Nd/ListView")
	if not list.get("ok",false):return
	for old: Node in list.content.get_children():old.queue_free()
	if dead+completed==0:return
	var built: Dictionary=_scene_of(STATE_ROW,{"Panel/Nd_Death":{"visible":dead>0},"Panel/Nd_Complete":{"visible":dead==0},
		"Nd_Death/Label":{"role":"source_text","text":str(dead)},"Nd_Complete/Label":{"role":"source_text","text":str(completed)}},{})
	if built.get("ok",false):_place(list.content,built.scene,_row_geometry(STATE_ROW),Vector2.ZERO)

## A button that names another window leaves the power saving mode for it.
func _leave_to(target: String) -> Dictionary:
	var owner: Object=hud()
	released.emit()
	match target:
		"SleepMode_Btn_Change":owner.open_card_dispatch()
		"SleepMode_Btn_MagicDoll":owner.open_doll_explore()
		"SleepMode_Btn_HolyStuff":owner.open_catalog("성물")
		_:owner._navigate(target)
	return {"ok":true,"target":target}

## --- Alarms --------------------------------------------------------------------

## One line (Nd_Info), the most urgent first: 사망, an attack by another
## player, 행동 불능 (가방 초과), 자동 사냥 that stopped.
func _alarm(owner: Object, state: Dictionary, dead: bool, auto: bool, low: bool) -> void:
	var line: String=""
	var mark: String="Img_Info"
	var attacked: bool=not str(state.get("attacker","")).is_empty() and float(state.get("attacked_age",INF))<ATTACK_SECONDS
	if auto:_was_auto=true
	if dead:
		line=DEATH_TEXT
		mark="Img_Death"
	elif attacked:
		line=UseText.original(ATTACKED).replace("{0}",str(state.attacker))
		mark="Img_Pvp"
	elif WeightRule.unable(owner.get("character_state")):
		line=WeightRule.sentence(WeightRule.UNABLE).replace("{0}",str(WeightRule.LIMIT_PERCENT))
	elif _was_auto and not auto:line=UseText.original(AUTO_STOPPED)
	_visible("SleepMode/Nd_Info",not line.is_empty())
	if not line.is_empty():
		_text("Nd_Info/Text_Info",line)
		for name: String in ["Img_Death","Img_Pvp","Img_Info"]:_visible("Nd_Info/Text_Info/"+name,name==mark)
		_mark_beside_line(line)
	if attacked!=_attacked:
		_attacked=attacked
		_visible("SleepMode/Pvp_RedBox_Info",attacked)
		var box: Node2D=_project(_scene,_out,"SleepMode/Pvp_RedBox_Info")
		if box!=null and attacked:box.play("Fx_Start",true)
	var warning: bool=low and not dead
	if warning!=_warning:
		_warning=warning
		_visible("Nd_Quick_Slot/Fx_DummyNode",warning)
		if warning:_scene.play("Slot_Ani",true)
		else:_scene.stop()

## The line is centred and as wide as its words (the client's Text adapts), so
## the mark stands by its first letter and not by the authored sample's.
func _mark_beside_line(line: String) -> void:
	if _shown.get("mark")==line:return
	_shown["mark"]=line
	var label: Node=_node(_scene,_out,"Nd_Info/Text_Info")
	if label==null or not label.has_meta("source_text"):return
	var spare: float=_node_size(_out,"Nd_Info/Text_Info").x-(label.get_meta("source_text") as Node2D).source_block().size.x
	for name: String in ["Img_Death","Img_Pvp","Img_Info"]:
		var picture: Node=_node(_scene,_out,"Nd_Info/Text_Info/"+name)
		if not picture is Node2D:continue
		if not picture.has_meta("authored_x"):picture.set_meta("authored_x",picture.position.x)
		picture.position.x=float(picture.get_meta("authored_x"))+spare*0.5

func _release() -> Dictionary:
	released.emit()
	return {"ok":true,"released":true}

## The buttons of the screen; every other touch is swallowed by the mode.
func buttons() -> Array:
	var found: Array=[]
	if not is_open():return found
	var names: Array[String]=["SleepMode/Btn_Sleepmode_Off",QUICK+"Btn_Skill_Slot_1"]
	for name: String in DISPATCHES:names.append(name+"/Nd/Button")
	for suffix: String in names:
		var node: Node=_node(_scene,_out,suffix)
		if node!=null and node.has_meta("source_button"):found.append(node.get_meta("source_button"))
	for row: Node2D in _shortcuts:
		for node: Node in row.source_nodes.values():
			if node.has_meta("source_button"):found.append(node.get_meta("source_button"))
	return found
