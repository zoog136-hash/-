extends "res://scripts/ui/original_ui/source_main_window_kit.gd"
## The original 523 패스 window (Pass_All with Pass_Tab_SeasonPass /
## Pass_Tab_GrowthPass in Nd_Pass_Tab) over the existing pass feature
## (world.unconfirmed523, domain "events": pass_rows / execute pass_purchase,
## pass_claim, pass_quest_claim). The window shows the progress the feature
## already records and offers only what it already allows; no pass, quest or
## purchase rule lives here.
## - Nd_Tab/ListView_Tab: one Pass_List_Button per pass of this server and
##   season (DescID name; Sp_New when something can be received).
## - Nd_Pass/ListView: one Pass_List_SlotSet_Daily per PassSystemLevel row
##   (LV, gauge, the RewardID / PremiumRewardID original item pictures, lock
##   before purchase, Nd_Complete once received). Btn_Accept on a reached row
##   receives that reward; Btn_Accept 패스 보상 받기 receives every receivable
##   one. Received tier rewards go to the 우편함 (runtime routes them as one
##   mail per tier, user decision 2026-12-10).
## - Btn_Buy_Common / Btn_BuyPremium: the feature's own purchase (its price,
##   period and order checks) after the HUD confirmation; disabled with the
##   feature's reason otherwise (Btn_Tooltip names it).
## - Pass_Tab_SeasonPass: 패스 미션 (PassSystemDailyQuestListID) / 시즌 미션
##   (PassSystemQuestListID) as Pass_List_Mission_All rows (title, the goal
##   progress the feature counts, pass experience; 보상 받기 runs the
##   feature's pass_quest_claim), the experience gauge, the period of the
##   current season rotation and the pass's own notice (PassUI*BottomDescID).
## Left out: the 모든 패스 check, the receive-all popup (Pass_Popup_Receive_All)
## and the shop detail popup, the tutorial button, BM pictures beyond the
## declared PassImageNode.
const ROOT="UI/Pass/Pass_All.csb"
const TAB_ROW="UI/Pass/Pass_List_Button.csb"
const LEVEL_ROW="UI/Pass/Pass_List_SlotSet_Daily.csb"
const MISSION_ROW="UI/Pass/Pass_List_Mission_All.csb"
const TABS={12:"UI/Pass/Pass_Tab_SeasonPass.csb",2:"UI/Pass/Pass_Tab_GrowthPass.csb"}
const TAB_ROOT={12:"Nd_Tab_SeasonPass/",2:"Nd_Tab_GrowthPass/"}
const Choices=preload("res://scripts/ui/patch523_reward_choice.gd")
const SLOT_EXCLUDED: Array[String]=["Nd_Grace","Nd_Properties","Nd_Properties_Smelt","Nd_Lock","Nd_Wrong","Sp_Center","Sp_Left_Top","Sp_Left_Middle","Sp_Right_Top","Sp_Left_Bottom","Label_Center","Sp_Random","Sp_Choice","Sp_Infinity","Sp_Check","Img_Enchant","Sp_Pause","Btn_Probability","Btn_Detail","Nd_Collected","Sp_Select"]
var selected: int=0
var mission_tab: String="daily"
var _passes: Array=[]
## Pictures drawn by the last build (tests).
var pictures: int=0

func required_members() -> Array[String]:
	return [ROOT,TAB_ROW,LEVEL_ROW,MISSION_ROW,TABS[12],"UI/Pass/Pass_Slot_Level.csb","UI/Pass/Pass_Slot_Common.csb","UI/Pass/Pass_Slot_Premium.csb","UI/CommonUi/Common_Slot.csb"]

func _root_member() -> String:
	return ROOT

func _runtime() -> Object:
	var owner: Object=world()
	return owner.get("unconfirmed523") if owner!=null else null

func _read() -> Dictionary:
	var runtime: Object=_runtime()
	if runtime==null or not runtime.has_method("pass_rows"):return _fail("source_pass_window_runtime_unavailable")
	var listed: Dictionary=runtime.pass_rows()
	if not listed.get("ok",false):return {"ok":false,"handled":false,"code":"source_pass_window_rows_unavailable","error":str(listed.get("error",""))}
	_passes=listed.get("passes",[])
	selected=clampi(selected,0,maxi(0,_passes.size()-1))
	return {"ok":true}

func open(parent: Node) -> Dictionary:
	var read: Dictionary=_read()
	if not read.get("ok",false):return read
	return open_window(parent)

func current() -> Dictionary:
	return _passes[selected] if selected<_passes.size() else {}

## Tier rewards the feature lets the player receive now (reason empty).
static func receivable(pass_entry: Dictionary) -> Array:
	var result: Array=[]
	for tier: Dictionary in pass_entry.get("tiers",[]):
		for premium: bool in [false,true]:
			var reward: Dictionary=tier.rewards[premium]
			if not bool(reward.claimed) and str(reward.reason).is_empty():result.append(reward)
	return result

static func quests_receivable(pass_entry: Dictionary, list: String) -> int:
	return (pass_entry.get("quests",{}).get(list,[]) as Array).filter(func(quest: Dictionary) -> bool: return not bool(quest.claimed) and str(quest.reason).is_empty()).size()

## --- Spec -----------------------------------------------------------------------

func _spec() -> Dictionary:
	var spec: Dictionary={}
	spec["FullFrameType_A/Img_bg1"]={"role":"consume"}
	spec["Nd_TopMenu/Btn_Close"]={"activate":Callable(self,"_close_requested")}
	for name: String in ["Nd_Tab_Hold_Growth","Nd_Tab_Hold_Season","Nd_All_Pass","Bg_PassBlack","Shop_Popup_Info_Detail","Pass_Popup_Receive_All","Nd_Pass/Tutorial_Btn"]:spec[name]={"exclude":true}
	var entry: Dictionary=current()
	spec["Nd_Hold_Pass"]={"visible":entry.is_empty()}
	if entry.is_empty():
		spec["Nd_Pass"]={"exclude":true}
		return spec
	for premium: bool in [false,true]:
		var p: String="Nd_Pass/Nd_PassInfo/"+("Nd_Pass_Premium/Btn_BuyPremium" if premium else "Nd_Pass_Common/Btn_Buy_Common")
		var open_sale: bool=str(entry.purchases[premium].reason).is_empty()
		spec[p]={"activate":Callable(self,"_buy").bind(premium),"displaystate":open_sale}
		spec[p+"/Normal"]={"visible":open_sale}
		spec[p+"/Disabled"]={"visible":not open_sale}
		spec["Nd_Pass/Nd_PassInfo/"+("Nd_Pass_Premium" if premium else "Nd_Pass_Common")+"/Btn_Tooltip"]={"activate":Callable(self,"_purchase_info").bind(premium)}
	var any: bool=not receivable(entry).is_empty()
	spec["Nd_Pass/Btn_Accept"]={"activate":Callable(self,"_receive_all"),"displaystate":any}
	spec["Nd_Pass/Btn_Accept/Normal"]={"visible":any}
	spec["Nd_Pass/Btn_Accept/Disabled"]={"visible":not any}
	return spec

## --- Fill -----------------------------------------------------------------------

func _fill(root: Node2D, out: Dictionary) -> Dictionary:
	pictures=0
	if _passes.is_empty():return {"ok":true,"passes":0}
	var tabs: Array=[]
	for index: int in range(_passes.size()):
		var entry: Dictionary=_passes[index]
		var name: String=str(entry.name) if not str(entry.name).is_empty() else ("시즌 패스" if int(entry.type_id)==12 else "성장 패스")
		var on: bool=index==selected
		var notice: bool=not receivable(entry).is_empty() or quests_receivable(entry,"daily")+quests_receivable(entry,"season")>0
		tabs.append({"member":TAB_ROW,"spec":{"Panel_Pass/Btn_On":{"visible":on,"activate":Callable(self,"_select").bind(index)},"Panel_Pass/Btn_Off":{"visible":not on,"activate":Callable(self,"_select").bind(index)},
			"Panel_Pass/Btn_On/Label":{"role":"source_text","text":name},"Panel_Pass/Btn_Off/Label":{"role":"source_text","text":name},"Panel_Pass/Sp_New":{"visible":notice}}})
	var placed: Dictionary=_fill_list(root,out,"Nd_Tab/ListView_Tab",tabs,NAN,true)
	if not placed.get("ok",false):return placed
	var entry: Dictionary=current()
	var listed: Dictionary=_virtual_list(root,out,"Nd_Pass/ListView",entry.tiers,_row_geometry(LEVEL_ROW).size,_build_level)
	if not listed.get("ok",false):return listed
	var tab: Dictionary=_mount_tab(root,out,entry)
	if not tab.get("ok",false):return tab
	return {"ok":true,"passes":_passes.size(),"pass_id":int(entry.id),"tiers":(entry.tiers as Array).size(),"mounted":int(listed.get("mounted",0)),
		"pictures":pictures,"missions":int(tab.get("missions",0)),"mission_tab":mission_tab,"receivable":receivable(entry).size()}

## Index of the next tier the pass experience has not reached.
static func _next_tier(entry: Dictionary) -> int:
	var tiers: Array=entry.get("tiers",[])
	for index: int in range(tiers.size()):
		if int(entry.experience)<int(tiers[index].experience):return index
	return tiers.size()

func _build_level(tier: Dictionary, key: String) -> Dictionary:
	var entry: Dictionary=current()
	var reached: bool=int(entry.experience)>=int(tier.experience)
	var index: int=(entry.tiers as Array).find(tier)
	var next: int=_next_tier(entry)
	var before: int=int(entry.tiers[index-1].experience) if index>0 else 0
	var span: int=maxi(1,int(tier.experience)-before)
	var percent: float=100.0 if reached else (100.0*clampf(float(int(entry.experience)-before)/float(span),0.0,1.0) if index==next else 0.0)
	var group: String="Nd_Progress/" if reached else "Nd_Normal/"
	var spec: Dictionary={"Panel_PassList/Nd_Normal":{"visible":not reached},"Panel_PassList/Nd_Progress":{"visible":reached},"Panel_PassList/Nd_Reward":{"exclude":true}}
	spec["Panel_PassList/"+group+"Nd_Gauge/Gauge"]={"role":"source_percent","percent":percent}
	var claimed_all: bool=bool(tier.rewards[false].claimed) and (bool(tier.rewards[true].claimed) or int(tier.rewards[true].reward_id)<=0)
	for state: String in ["Nd_Off","Nd_Progress","Nd_Complete"]:
		var shown: bool=(state=="Nd_Off" and not reached) or (state=="Nd_Progress" and reached and not claimed_all) or (state=="Nd_Complete" and reached and claimed_all)
		spec["Panel_PassList/"+group+"Pass_Slot_Level/"+state]={"visible":shown}
		spec["Panel_PassList/"+group+"Pass_Slot_Level/"+state+"/Label_Num"]={"role":"source_text","text":str(int(tier.level))}
	for premium: bool in [false,true]:
		var reward: Dictionary=tier.rewards[premium]
		var slot: String="Panel_PassList/"+group+(("Nd_Premium/" if premium else "Nd_Common/") if reached else "")+("Premium_Slot/" if premium else "Common_Slot/")
		var bought: bool=bool(entry.premium if premium else entry.base)
		spec[slot+"Sp_IconSample"]={"role":"source_asset_slot","visible":false}
		var amount: int=int(reward.amount)
		spec[slot+"Text_Amount"]={"role":"source_text","text":_number(amount),"visible":amount>1}
		spec[slot+"Nd_Disabled"]={"visible":not reached}
		spec[slot+"Nd_Lock"]={"visible":not bought}
		spec[slot+"Nd_Complete"]={"visible":bool(reward.claimed)}
		spec[slot+"Button_Tooltip"]={"activate":Callable(self,"_reward_info").bind(reward)}
		if reached:
			var ready: bool=not bool(reward.claimed) and str(reward.reason).is_empty()
			spec["Panel_PassList/Nd_Progress/"+("Nd_Premium/" if premium else "Nd_Common/")+"Btn_Accept"]={"visible":ready,"activate":Callable(self,"_claim").bind(reward.request.duplicate(true))}
	var row_out: Dictionary={}
	var built: Dictionary=_scene_of(LEVEL_ROW,spec,row_out,key)
	if not built.get("ok",false):return built
	var drawn: int=0
	for premium: bool in [false,true]:
		var item: int=int(tier.rewards[premium].item_class_id)
		if item<=0:continue
		var suffix: String=group+(("Nd_Premium/" if premium else "Nd_Common/") if reached else "")+("Premium_Slot/" if premium else "Common_Slot/")+"Sp_IconSample"
		var located: Dictionary=_locate(built.scene,row_out,suffix)
		if located.get("ok",false) and _show_item_icon(located.player,located.offset,Choices.describe_choice_icon(item,str(tier.rewards[premium].summary))):drawn+=1
	pictures+=drawn
	return {"ok":true,"scene":built.scene,"origin":_row_geometry(LEVEL_ROW).origin,"pictures":drawn}

## Mounts the pass type's tab member into Nd_Pass_Tab (as the client adds it).
func _mount_tab(root: Node2D, out: Dictionary, entry: Dictionary) -> Dictionary:
	var type_id: int=int(entry.type_id)
	if not TABS.has(type_id):return {"ok":true,"missions":0}
	var holder: Dictionary=_locate(root,out,"Nd_Pass_Tab")
	if not holder.get("ok",false):return holder
	var node: Variant=holder.player.source_nodes.get(holder.offset)
	if not node is Node:return _fail("source_pass_window_tab_holder_missing")
	var p: String=TAB_ROOT[type_id]
	var daily: bool=mission_tab=="daily"
	var spec: Dictionary={}
	spec[p+"Nd_TabMenu/Btn_Pass_On"]={"visible":daily}
	spec[p+"Nd_TabMenu/Btn_Pass_Off"]={"visible":not daily,"activate":Callable(self,"_mission_tab").bind("daily")}
	spec[p+"Nd_TabMenu/Btn_Season_On"]={"visible":not daily}
	spec[p+"Nd_TabMenu/Btn_Season_Off"]={"visible":daily,"activate":Callable(self,"_mission_tab").bind("season")}
	spec[p+"Nd_TabMenu/Sprite_New_Pass"]={"visible":quests_receivable(entry,"daily")>0}
	spec[p+"Nd_TabMenu/Sprite_New_Season"]={"visible":quests_receivable(entry,"season")>0}
	var next: int=_next_tier(entry)
	var tiers: Array=entry.tiers
	var goal: int=int(tiers[mini(next,tiers.size()-1)].experience) if not tiers.is_empty() else 0
	var experience: int=int(entry.experience)
	var done_daily: int=(entry.quests.daily as Array).filter(func(quest: Dictionary) -> bool: return bool(quest.claimed)).size()
	var info: String=p+"Nd_MissionInfo/Panel_Mission/ExpInfo/"
	spec[info+"Gauge"]={"role":"source_percent","percent":100.0*clampf(float(experience)/float(maxi(1,goal)),0.0,1.0)}
	spec[info+"Label"]={"role":"source_text","text":"일간 미션 달성(%d/%d)" % [done_daily,(entry.quests.daily as Array).size()]}
	spec[info+"Label_Num"]={"role":"source_text","text":"%s / %s (%d%%)" % [_number(experience),_number(goal),int(100.0*clampf(float(experience)/float(maxi(1,goal)),0.0,1.0))]}
	spec[p+"Nd_MissionInfo/Panel_Mission/Nd_Complete"]={"visible":next>=tiers.size()}
	spec[p+"Nd_TitleInfo/Label_Date_Bonus"]={"role":"source_text","text":_period(entry.season)}
	if not str(entry.image_node).is_empty():spec[p+"Nd_TitleInfo/Nd_Img/"+str(entry.image_node)]={"visible":true}
	var notice: String=str(entry.notice2 if not daily and not str(entry.notice2).is_empty() else entry.notice)
	if not notice.is_empty():spec[p+"Label_Notice"]={"role":"source_text","text":notice}
	var tab_out: Dictionary={}
	var built: Dictionary=_scene_of(str(TABS[type_id]),spec,tab_out)
	if not built.get("ok",false):return built
	(node as Node).add_child(built.scene)
	var quests: Array=entry.quests[mission_tab]
	var listed: Dictionary=_virtual_list(built.scene,tab_out,p+"Nd_MissionInfo/Panel_Mission/ListView",quests,_row_geometry(MISSION_ROW).size,_build_mission.bind(daily)) if not quests.is_empty() else {"ok":true}
	if not listed.get("ok",false):return listed
	return {"ok":true,"missions":quests.size()}

func _build_mission(quest: Dictionary, key: String, daily: bool) -> Dictionary:
	var state: String="Mission_Progress"
	if bool(quest.claimed):state="Mission_Complete"
	elif str(quest.reason).is_empty():state="Mission_Reward"
	elif not str(quest.eligible).is_empty():state="Mission_Lock"
	var spec: Dictionary={}
	for name: String in ["Mission_Complete","Mission_Reward","Mission_Lock","Mission_Progress"]:
		if name!=state:spec["Panel/"+name]={"exclude":true}
	var p: String="Panel/"+state+"/"
	var title: String=str(quest.title) if not str(quest.title).is_empty() else ("[패스 미션]" if daily else "[시즌 미션]")
	spec[p+"Label_Title"]={"role":"source_text","text":title}
	spec[p+"Label_Mission"]={"role":"source_text","text":str(quest.detail)}
	var slot: String=p+"Common_Slim_ItemSlot/"
	for name: String in SLOT_EXCLUDED:spec[slot+name]={"exclude":true}
	spec[slot+"Text_Amount"]={"role":"source_text","text":_number(int(quest.reward_exp)),"visible":int(quest.reward_exp)>0}
	spec[slot+"Btn"]={"activate":Callable(self,"_message_tap").bind("패스 경험치 +%s" % _number(int(quest.reward_exp)))}
	if state=="Mission_Reward":
		spec[p+"Button"]={"activate":Callable(self,"_claim").bind(quest.request.duplicate(true))}
	if state=="Mission_Lock":
		# The 120-wide original line holds a short condition ("오픈 레벨 : 30");
		# a goal this game does not connect has no original condition: 미해석.
		var condition: String=str(quest.eligible)
		spec[p+"Nd_Lock/Label_Condition"]={"role":"source_text","text":condition if condition.length()<=12 else "미해석"}
	var built: Dictionary=_scene_of(MISSION_ROW,spec,{},key)
	if built.get("ok",false):
		built["origin"]=_row_geometry(MISSION_ROW).origin
		# Mission_Complete / _Reward / _Lock are authored transparent; the
		# row's timeline frame 0 holds every state opaque (the shown one is
		# the only one bound).
		built.scene.seek_frame(0.0)
	return built

static func _period(season: Array) -> String:
	if season.size()!=2 or int(season[1])<=0:return ""
	# Source datetimes are Korea time (UTC+9).
	var start: Dictionary=Time.get_datetime_dict_from_unix_time(int(season[0])+9*3600)
	var end: Dictionary=Time.get_datetime_dict_from_unix_time(int(season[1])+9*3600)
	return "기간 : %04d. %02d. %02d ~ %04d. %02d. %02d" % [start.year,start.month,start.day,end.year,end.month,end.day]

## --- Actions --------------------------------------------------------------------

func _select(index: int) -> Dictionary:
	if _dragged():return {"ok":true,"ignored_after_drag":true}
	if index==selected:return {"ok":true,"same":true}
	selected=index
	mission_tab="daily"
	return _stage()

func _mission_tab(tab: String) -> Dictionary:
	if _dragged():return {"ok":true,"ignored_after_drag":true}
	mission_tab=tab
	return _stage()

func _reward_info(reward: Dictionary) -> Dictionary:
	if _dragged():return {"ok":true,"ignored_after_drag":true}
	if int(reward.get("item_class_id",0))>0:return _open_item_info(int(reward.item_class_id))
	_message(str(reward.get("summary","")))
	return {"ok":true,"named":true}

func _message_tap(text: String) -> Dictionary:
	if _dragged():return {"ok":true,"ignored_after_drag":true}
	_message(text)
	return {"ok":true}

func _purchase_info(premium: bool) -> Dictionary:
	if _dragged():return {"ok":true,"ignored_after_drag":true}
	var purchase: Dictionary=current().get("purchases",{}).get(premium,{})
	var reason: String=str(purchase.get("reason",""))
	var price: Dictionary=purchase.get("price",{})
	_message(reason if not reason.is_empty() else "%s · 가격 %s" % ["프리미엄 구매" if premium else "일반 구매",_number(int(price.get("amount",0)))])
	return {"ok":true}

## 일반 / 프리미엄 구매: the feature's own purchase after the HUD confirmation.
func _buy(premium: bool) -> Dictionary:
	if _dragged():return {"ok":true,"ignored_after_drag":true}
	var purchase: Dictionary=current().get("purchases",{}).get(premium,{})
	if not str(purchase.get("reason","x")).is_empty():
		_message(str(purchase.get("reason","구매할 수 없습니다")))
		return {"ok":false}
	var owner: Object=hud()
	if owner==null or not owner.has_method("confirm_action"):return _fail("source_pass_window_confirmation_unavailable")
	var request: Dictionary=purchase.request.duplicate(true)
	owner.call("confirm_action","패스","%s\n가격 %s" % ["프리미엄 구매" if premium else "일반 구매",_number(int(purchase.price.get("amount",0)))],"구매",func(_count: int) -> void: _execute(request,"구매했습니다"))
	return {"ok":true,"quoted":"pass_purchase"}

func _claim(request: Dictionary) -> Dictionary:
	if _dragged():return {"ok":true,"ignored_after_drag":true}
	return _execute(request,"우편함으로 보냈습니다" if str(request.get("action",""))=="pass_claim" else "패스 경험치를 받았습니다")

## 패스 보상 받기: every receivable tier reward, one execute each (each saves);
## a refusal stops and shows the feature's reason.
func _receive_all() -> Dictionary:
	if _dragged():return {"ok":true,"ignored_after_drag":true}
	var count: int=0
	for _guard: int in range(256):
		var ready: Array=receivable(current())
		if ready.is_empty():break
		var result: Dictionary=_run(ready[0].request.duplicate(true))
		if not result.get("ok",false):
			_message(str(result.get("error","받을 수 없습니다")))
			break
		count+=1
	if count>0:_message("패스 보상 %d개를 우편함으로 보냈습니다" % count)
	elif receivable(current()).is_empty():_message("획득 가능한 보상이 없습니다.")
	if is_open():_stage()
	return {"ok":count>0,"received":count}

func _run(request: Dictionary) -> Dictionary:
	var runtime: Object=_runtime()
	if runtime==null:return _fail("source_pass_window_runtime_unavailable")
	var result: Dictionary=runtime.execute("events",request,int(runtime.state.get("revision",-1)),str(runtime.fingerprint()))
	_read()
	return result

func _execute(request: Dictionary, success: String) -> Dictionary:
	var result: Dictionary=_run(request)
	_notify(result,success)
	if is_open():_stage()
	return result
