extends "res://scripts/ui/original_ui/source_main_window_kit.gd"
const FeatureReview=preload("res://scripts/ui/original_ui/source_main_awakening_review.gd")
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
##   one, through the feature's own pass_claim (its current grant: no
##   original text or table names a mailbox route for pass rewards, so the
##   existing path is kept).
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
## Last frames of the row's Fx_On (5-60) and Fx_OnLock (65-120).
const REACHED_PREMIUM_FRAME: float=60.0
const REACHED_LOCKED_FRAME: float=120.0
## Pass_Slot_Level: last frame of its Fx_On (5-60); Nd_Complete shows at 0.
const BADGE_LIT_FRAME: float=60.0
const BADGE_RECEIVED_FRAME: float=0.0
const MISSION_ROW="UI/Pass/Pass_List_Mission_All.csb"
const TABS={12:"UI/Pass/Pass_Tab_SeasonPass.csb",2:"UI/Pass/Pass_Tab_GrowthPass.csb"}
const TAB_ROOT={12:"Nd_Tab_SeasonPass/",2:"Nd_Tab_GrowthPass/"}
const Choices=preload("res://scripts/ui/patch523_reward_choice.gd")
const IMAGES=preload("res://scripts/ui/source523_image_assets.gd")
const SLOT_EXCLUDED: Array[String]=["Nd_Grace","Nd_Properties","Nd_Properties_Smelt","Nd_Lock","Nd_Wrong","Sp_Center","Sp_Left_Top","Sp_Left_Middle","Sp_Right_Top","Sp_Left_Bottom","Label_Center","Sp_Random","Sp_Choice","Sp_Infinity","Sp_Check","Img_Enchant","Sp_Pause","Btn_Probability","Btn_Detail","Nd_Collected","Sp_Select"]
## The passes' prices (MarketPayment.ClassID): Currency 1 Adena, 4 Diamond.
const CURRENCY_NAMES={1:"아데나",4:"다이아"}
var selected: int=0
var mission_tab: String="daily"
var _passes: Array=[]
## What the mounted window shows, for _update_in_place: {pass, spec, tabs
## ([scene, keys] per pass), tiers, bought, experience, tab}.
var _mounted: Dictionary={}
## Pictures drawn by the last build (tests).
var pictures: int=0

func required_members() -> Array[String]:
	return [ROOT,TAB_ROW,LEVEL_ROW,MISSION_ROW,TABS[12],"UI/Pass/Pass_Slot_Level.csb","UI/Pass/Pass_Slot_Common.csb","UI/Pass/Pass_Slot_Premium.csb","UI/CommonUi/Common_Slot.csb"]

func _root_member() -> String:
	return ROOT

func _runtime() -> Object:
	var owner: Object=world()
	return owner.get("unconfirmed523") if owner!=null else null

## quests=false: the passes without their missions (the opening frame; the
## deferred mission tab reads them again with missions).
func _read(quests: bool=true) -> Dictionary:
	var runtime: Object=_runtime()
	if runtime==null or not runtime.has_method("pass_rows"):return _fail("source_pass_window_runtime_unavailable")
	var listed: Dictionary=runtime.pass_rows(quests)
	if not listed.get("ok",false):return {"ok":false,"handled":false,"code":"source_pass_window_rows_unavailable","error":str(listed.get("error",""))}
	_passes=listed.get("passes",[])
	selected=clampi(selected,0,maxi(0,_passes.size()-1))
	return {"ok":true}

func open(parent: Node) -> Dictionary:
	var read: Dictionary=_read(false)
	if not read.get("ok",false):return read
	_defer_tab=true
	if not is_open():_cache.remember(_pack)
	var opened: Dictionary=open_window(parent)
	_defer_tab=false
	return opened

## Closing returns what the window added to the shared UI caches.
var _cache=preload("res://scripts/ui/original_ui/source_window_cache_floor.gd").new()
var last_release: Dictionary={}
func close() -> void:
	var was_open: bool=is_open()
	super.close()
	if was_open:last_release=_cache.release(_pack)

## The opening shows the frame, the pass tabs and the purchase buttons
## first; the level list mounts on the next frame and the mission tab
## (Pass_Tab_SeasonPass and its rows) on the one after, so the window
## appears within the first-open budget. Later restages
## (tab / pass / mission switches) build it at once.
var _defer_tab: bool=false
var _tab_generation: int=0

## Runs `step` at the next frame's process (after the current one is drawn).
static func _next_frame(step: Callable) -> void:
	var tree := Engine.get_main_loop() as SceneTree
	if tree==null:
		step.call()
		return
	tree.process_frame.connect(step,CONNECT_ONE_SHOT)

func _mount_levels_later(generation: int) -> void:
	if generation!=_tab_generation or not is_open():return
	var listed: Dictionary=_virtual_list(_scene,_out,"Nd_Pass/ListView",current().tiers,_row_geometry(LEVEL_ROW).size,_build_level)
	if last_result.get("filled") is Dictionary:
		last_result.filled["mounted"]=int(listed.get("mounted",0))
		last_result.filled["pictures"]=pictures
	if not listed.get("ok",false):
		last_result["levels_problem"]=listed
		return
	_mounted["tiers"]=current().tiers
	_next_frame(Callable(self,"_mount_tab_later").bind(generation))

func _mount_tab_later(generation: int) -> void:
	if generation!=_tab_generation or not is_open():return
	_read()
	var mounted: Dictionary=_mount_tab(_scene,_out,current())
	if last_result.get("filled") is Dictionary:last_result.filled["missions"]=int(mounted.get("missions",0))
	if not mounted.get("ok",false):last_result["tab_problem"]=mounted
	else:_mounted["tab"]=true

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
	# Decorative emitters left out: no particle setup on open, no per-frame cost.
	spec["FullFrameType_A/Fx_Img_BG_Particle"]={"exclude":true}
	spec["Nd_TopMenu/Btn_Close"]={"activate":Callable(self,"_close_requested")}
	for name: String in ["Nd_Tab_Hold_Growth","Nd_Tab_Hold_Season","Nd_All_Pass","Bg_PassBlack","Shop_Popup_Info_Detail","Pass_Popup_Receive_All","Nd_Pass/Tutorial_Btn"]:spec[name]={"exclude":true}
	var entry: Dictionary=current()
	# The empty-state notice (its art is a whole other atlas page) is built
	# only when there is no pass to show.
	spec["Nd_Hold_Pass"]=_shown(entry.is_empty())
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
		tabs.append({"member":TAB_ROW,"spec":{"Panel_Pass/Btn_On":{"visible":on,"activate":Callable(self,"_select").bind(index)},"Panel_Pass/Btn_Off":{"visible":not on,"activate":Callable(self,"_select").bind(index)},
			"Panel_Pass/Btn_On/Label":{"role":"source_text","text":name},"Panel_Pass/Btn_Off/Label":{"role":"source_text","text":name},"Panel_Pass/Sp_New":{"visible":_has_notice(entry)}}})
	var placed: Dictionary=_fill_list(root,out,"Nd_Tab/ListView_Tab",tabs,NAN,true)
	if not placed.get("ok",false):return placed
	var entry: Dictionary=current()
	_mounted={"pass":selected,"spec":_spec(),"tabs":range(tabs.size()).map(func(i: int) -> Array:return [placed.scenes[i],placed.outs[i]]),"bought":[entry.base,entry.premium],"experience":int(entry.experience)}
	_tab_generation+=1
	if _defer_tab:
		_next_frame(Callable(self,"_mount_levels_later").bind(_tab_generation))
		return {"ok":true,"passes":_passes.size(),"pass_id":int(entry.id),"tiers":(entry.tiers as Array).size(),"mounted":0,"pictures":0,"missions":0,"mission_tab":mission_tab,"receivable":receivable(entry).size(),"deferred":true}
	var listed: Dictionary=_virtual_list(root,out,"Nd_Pass/ListView",entry.tiers,_row_geometry(LEVEL_ROW).size,_build_level)
	if not listed.get("ok",false):return listed
	var tab: Dictionary=_mount_tab(root,out,entry)
	if not tab.get("ok",false):return tab
	_mounted.merge({"tiers":entry.tiers,"tab":true})
	return {"ok":true,"passes":_passes.size(),"pass_id":int(entry.id),"tiers":(entry.tiers as Array).size(),"mounted":int(listed.get("mounted",0)),
		"pictures":pictures,"missions":int(tab.get("missions",0)),"mission_tab":mission_tab,"receivable":receivable(entry).size()}

static func _has_notice(entry: Dictionary) -> bool:
	return not receivable(entry).is_empty() or quests_receivable(entry,"daily")+quests_receivable(entry,"season")>0

## After a receipt on the shown pass: the level rows that changed, the
## buttons, the passes' new marks and the mission tab. The window is not built
## again. False when it has to be (another pass, a purchase, still opening).
func _update_in_place() -> bool:
	var entry: Dictionary=current()
	if not is_open() or not _mounted.has("tab") or _mounted.pass!=selected or _mounted.bought!=[entry.get("base"),entry.get("premium")] or (_mounted.tabs as Array).size()!=_passes.size():return false
	var spec: Dictionary=_spec()
	if not _same_unbound(_mounted.spec,spec) or not _apply_changed_bindings(_scene,_out,_mounted.spec,spec):return false
	_mounted.spec=spec
	for index: int in range(_passes.size()):
		var mark: Dictionary=_locate(_mounted.tabs[index][0],_mounted.tabs[index][1],"Panel_Pass/Sp_New")
		if not mark.get("ok",false) or not mark.player.set_bound_visible(mark.offset,_has_notice(_passes[index])).get("ok",false):return false
	var list: Dictionary=_list(_scene,_out,"Nd_Pass/ListView")
	var view: Dictionary=_scrolls.get(list.get("key",""),{})
	if not view.has("mounted"):return false
	# A new experience moves the gauges: every mounted row changes with it.
	var gauges: bool=int(entry.experience)!=int(_mounted.experience)
	view.rows=entry.tiers
	for index: int in view.mounted.keys():
		if not gauges and entry.tiers[index]==_mounted.tiers[index]:continue
		var row: Node2D=view.mounted[index]
		view.mounted.erase(index)
		row.hide()
		row.queue_free()
	view.prune=true
	if not _mount_list_rows(list.key,view,float(view.value)).get("ok",false):return false
	_mounted.tiers=entry.tiers
	_mounted.experience=int(entry.experience)
	return _remount_tab(true)

## Builds only the pass type's tab (gauge, 패스 / 시즌 미션 list) again.
func _remount_tab(keep_scroll: bool) -> bool:
	if not is_open() or not _mounted.has("tab"):return false
	var holder: Dictionary=_locate(_scene,_out,"Nd_Pass_Tab")
	if not holder.get("ok",false):return false
	var old: Array=[]
	for child: Node in (holder.player.source_nodes[holder.offset] as Node).get_children():
		if child.has_method("project_player"):old.append(child)
	var at: Dictionary={}
	for key: String in _scrolls:at[key]=float(_scrolls[key].get("value",0.0))
	if not _mount_tab(_scene,_out,current()).get("ok",false):return false
	for child: Node2D in old:
		child.hide()
		child.queue_free()
	if keep_scroll:
		for key: String in at:
			if _scrolls.has(key) and float(_scrolls[key].get("value",0.0))!=at[key]:_scroll_to(key,at[key])
	return true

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
	# Only the shown state group is bound (each holds three slot projects).
	var spec: Dictionary={"Panel_PassList/Nd_Normal":{"visible":true} if not reached else {"exclude":true},
		"Panel_PassList/Nd_Progress":{"visible":true} if reached else {"exclude":true},"Panel_PassList/Nd_Reward":{"exclude":true}}
	spec["Panel_PassList/"+group+"Nd_Gauge/Gauge"]={"role":"source_percent","percent":percent}
	var claimed_all: bool=bool(tier.rewards[false].claimed) and (bool(tier.rewards[true].claimed) or int(tier.rewards[true].reward_id)<=0)
	# Glows the level badge authors transparent or hidden at rest.
	for glow: String in ["Fx_Glow","Fx_Glow_Square_2","Sp_Glow_Light"]:spec["Panel_PassList/"+group+"Pass_Slot_Level/Nd_Progress/"+glow]={"exclude":true}
	for state: String in ["Nd_Off","Nd_Progress","Nd_Complete"]:
		var shown: bool=(state=="Nd_Off" and not reached) or (state=="Nd_Progress" and reached and not claimed_all) or (state=="Nd_Complete" and reached and claimed_all)
		spec["Panel_PassList/"+group+"Pass_Slot_Level/"+state]=_shown(shown)
		if shown:spec["Panel_PassList/"+group+"Pass_Slot_Level/"+state+"/Label_Num"]={"role":"source_text","text":str(int(tier.level))}
	for premium: bool in [false,true]:
		var reward: Dictionary=tier.rewards[premium]
		var slot: String="Panel_PassList/"+group+(("Nd_Premium/" if premium else "Nd_Common/") if reached else "")+("Premium_Slot/" if premium else "Common_Slot/")
		var bought: bool=bool(entry.premium if premium else entry.base)
		spec[slot+"Sp_IconSample"]={"role":"source_asset_slot","visible":false}
		var amount: int=int(reward.amount)
		spec[slot+"Text_Amount"]={"role":"source_text","text":_number(amount),"visible":true} if amount>1 else {"exclude":true}
		spec[slot+"Nd_Disabled"]=_shown(not reached)
		spec[slot+"Nd_Lock"]=_shown(not bought)
		spec[slot+"Nd_Complete"]=_shown(bool(reward.claimed))
		spec[slot+"Button_Tooltip"]={"activate":Callable(self,"_reward_info").bind(reward)}
		if reached:
			var ready: bool=not bool(reward.claimed) and str(reward.reason).is_empty()
			spec["Panel_PassList/Nd_Progress/"+("Nd_Premium/" if premium else "Nd_Common/")+"Btn_Accept"]={"visible":true,"activate":Callable(self,"_claim").bind(reward.request.duplicate(true))} if ready else {"exclude":true}
	var row_out: Dictionary={}
	var built: Dictionary=_scene_of(LEVEL_ROW,spec,row_out,key)
	if not built.get("ok",false):return built
	# A reached row is authored transparent (Nd_Progress and its 받기 buttons,
	# alpha 0): it shows at the end of the row's own animation, Fx_On with the
	# premium pass and Fx_OnLock (no premium button) without it.
	# Its level badge does the same: Fx_On ends lit, frame 0 is the received one.
	if reached:
		built.scene.seek_frame(REACHED_PREMIUM_FRAME if bool(entry.premium) else REACHED_LOCKED_FRAME)
		var badge: Dictionary=_locate(built.scene,row_out,"Nd_Progress/Pass_Slot_Level/"+("Nd_Complete" if claimed_all else "Nd_Progress"))
		if badge.get("ok",false):badge.player.seek_frame(BADGE_RECEIVED_FRAME if claimed_all else BADGE_LIT_FRAME)
	var drawn: int=0
	for premium: bool in [false,true]:
		var picture: Dictionary=_reward_picture(tier.rewards[premium])
		if picture.is_empty():continue
		var suffix: String=group+(("Nd_Premium/" if premium else "Nd_Common/") if reached else "")+("Premium_Slot/" if premium else "Common_Slot/")+"Sp_IconSample"
		var located: Dictionary=_locate(built.scene,row_out,suffix)
		if located.get("ok",false) and _show_item_icon(located.player,located.offset,picture):drawn+=1
	pictures+=drawn
	return {"ok":true,"scene":built.scene,"origin":_row_geometry(LEVEL_ROW).origin,"pictures":drawn}

## The original picture of a tier or mission reward: an item reward's item
## picture, otherwise the reward's own icon (Reward.RewardIconID -> Icon ->
## AssetView: the pass experience badge, the season pass buff); {} without one.
static func _reward_picture(reward: Dictionary) -> Dictionary:
	var item: int=int(reward.get("item_class_id",0))
	if item>0:return Choices.describe_choice_icon(item,str(reward.get("summary","")))
	return _asset_picture(int(reward.get("icon_asset_id",0)))

static func _asset_picture(asset_id: int) -> Dictionary:
	if asset_id<=0:return {}
	var resolved: Dictionary=IMAGES.resolve_asset(asset_id)
	return resolved if resolved.get("ok",false) and resolved.get("texture") is Texture2D else {}

## A row node that is not shown is left out of the bound scope (each one
## is a subtree of sprites the renderer would otherwise build hidden).
static func _shown(visible: bool) -> Dictionary:
	return {"visible":true} if visible else {"exclude":true}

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
	for light: String in ["Fx_Particle_Light_1","Fx_Particle_Light_2","Fx_Particle_Light_3"]:spec[p+"Nd_TitleInfo/Nd_ImgBM/"+light]={"exclude":true}
	var notice: String=str(entry.notice2 if not daily and not str(entry.notice2).is_empty() else entry.notice)
	if not notice.is_empty():spec[p+"Label_Notice"]={"role":"source_text","text":_dated(notice,entry.season)}
	var tab_out: Dictionary={}
	var built: Dictionary=_scene_of(str(TABS[type_id]),spec,tab_out)
	if not built.get("ok",false):return built
	(node as Node).add_child(built.scene)
	var quests: Array=entry.quests[mission_tab]
	var listed: Dictionary=_virtual_list(built.scene,tab_out,p+"Nd_MissionInfo/Panel_Mission/ListView",quests,_row_geometry(MISSION_ROW).size,_build_mission.bind(daily)) if not quests.is_empty() else {"ok":true}
	if not listed.get("ok",false):return listed
	return {"ok":true,"missions":quests.size()}

func _build_mission(quest: Dictionary, key: String, daily: bool) -> Dictionary:
	# Complete / receivable / in progress. Mission_Lock is the client's
	# open-level lock ("오픈 레벨 : 30"); no pass mission here has an open
	# level, so a goal the game does not count stays 진행 중 at its count.
	var state: String="Mission_Progress"
	if bool(quest.claimed):state="Mission_Complete"
	elif str(quest.reason).is_empty():state="Mission_Reward"
	var spec: Dictionary={}
	for name: String in ["Mission_Complete","Mission_Reward","Mission_Lock","Mission_Progress"]:
		if name!=state:spec["Panel/"+name]={"exclude":true}
	var p: String="Panel/"+state+"/"
	# The unlock effect lines play only with Fx_Unlock (not at rest).
	if state=="Mission_Progress":spec[p+"Nd_Effect"]={"exclude":true}
	var title: String=str(quest.title) if not str(quest.title).is_empty() else ("[패스 미션]" if daily else "[시즌 미션]")
	spec[p+"Label_Title"]={"role":"source_text","text":title}
	spec[p+"Label_Mission"]={"role":"source_text","text":str(quest.get("mission_text","")) if not str(quest.get("mission_text","")).is_empty() else str(quest.title)}
	var slot: String=p+"Common_Slim_ItemSlot/"
	for name: String in SLOT_EXCLUDED:spec[slot+name]={"exclude":true}
	spec[slot+"Text_Amount"]={"role":"source_text","text":_number(int(quest.reward_exp)),"visible":int(quest.reward_exp)>0}
	spec[slot+"Btn"]={"activate":Callable(self,"_message_tap").bind("패스 경험치 +%s" % _number(int(quest.reward_exp)))}
	if state=="Mission_Reward":
		spec[p+"Button"]={"activate":Callable(self,"_claim").bind(quest.request.duplicate(true))}
	var row_out: Dictionary={}
	var built: Dictionary=_scene_of(MISSION_ROW,spec,row_out,key)
	if built.get("ok",false):
		var located: Dictionary=_locate(built.scene,row_out,slot+"Sp_IconSample")
		var picture: Dictionary=_asset_picture(int(quest.get("reward_icon_asset_id",0)))
		if located.get("ok",false) and not picture.is_empty() and _show_item_icon(located.player,located.offset,picture):pictures+=1
		built["origin"]=_row_geometry(MISSION_ROW).origin
		# Mission_Complete / _Reward / _Lock are authored transparent; the
		# row's timeline frame 0 holds every state opaque (the shown one is
		# the only one bound).
		built.scene.seek_frame(0.0)
	return built

## The pass's own notice names the last day of its first service season
## ("… 11월 18일 까지 구매 가능합니다"); this season's last day is shown.
static func _dated(notice: String, season: Array) -> String:
	if season.size()!=2 or int(season[1])<=0:return notice
	var end: Dictionary=Time.get_datetime_dict_from_unix_time(int(season[1])+9*3600)
	return RegEx.create_from_string("\\d+월 ?\\d+일(?= ?까지 ?구매)").sub(notice,"%d월 %d일" % [end.month,end.day],true)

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
	# Another pass starts at its own top; the pass tabs keep their place.
	for key: String in _scrolls:
		if key!="Nd_Tab/ListView_Tab":_scrolls[key]["value"]=0.0
	return _stage()

func _mission_tab(tab: String) -> Dictionary:
	if _dragged():return {"ok":true,"ignored_after_drag":true}
	mission_tab=tab
	return {"ok":true,"mission_tab":tab} if _remount_tab(false) else _stage()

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
	_message(reason if not reason.is_empty() else "%s · 가격 %s" % ["프리미엄 구매" if premium else "일반 구매",_price_text(price)])
	return {"ok":true}

static func _price_text(price: Dictionary) -> String:
	return ("%s %s" % [CURRENCY_NAMES.get(int(price.get("id",0)),""),_number(int(price.get("amount",0)))]).strip_edges()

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
	FeatureReview.request(owner,"패스","%s\n가격 %s" % ["프리미엄 구매" if premium else "일반 구매",_price_text(purchase.price)],"구매",func(_count: int) -> void: _execute(request,"구매했습니다"))
	return {"ok":true,"quoted":"pass_purchase"}

func _claim(request: Dictionary) -> Dictionary:
	if _dragged():return {"ok":true,"ignored_after_drag":true}
	return _execute(request,"보상을 받았습니다" if str(request.get("action",""))=="pass_claim" else "패스 경험치를 받았습니다")

## 패스 보상 받기: every receivable tier reward, one execute each (each saves);
## a refusal stops and shows the feature's reason.
func _receive_all() -> Dictionary:
	if _dragged():return {"ok":true,"ignored_after_drag":true}
	var count: int=0
	var refused: String=""
	for _guard: int in range(256):
		var ready: Array=receivable(current())
		if ready.is_empty():break
		var result: Dictionary=_run(ready[0].request.duplicate(true))
		if not result.get("ok",false):
			refused=str(result.get("error",""))
			if refused.is_empty():refused="받을 수 없습니다"
			break
		count+=1
	# The HUD has one message label. Keep the refusal alongside any
	# already committed rewards instead of overwriting it in the same frame.
	_message(_batch_notice(count,refused))
	if is_open() and not _update_in_place():_stage()
	return {"ok":count>0,"received":count}

static func _batch_notice(count: int, refused: String) -> String:
	if count==0:return refused if not refused.is_empty() else "획득 가능한 보상이 없습니다."
	if not refused.is_empty():return "패스 보상 %d개 수령 · 다음 보상 미수령 · %s" % [count,refused]
	return "패스 보상 %d개를 받았습니다" % count

func _run(request: Dictionary) -> Dictionary:
	var runtime: Object=_runtime()
	if runtime==null:return _fail("source_pass_window_runtime_unavailable")
	var result: Dictionary=runtime.execute("events",request,int(runtime.state.get("revision",-1)),str(runtime.fingerprint()))
	_read()
	return result

func _execute(request: Dictionary, success: String) -> Dictionary:
	var result: Dictionary=_run(request)
	_notify(result,success)
	if is_open() and not _update_in_place():_stage()
	return result
