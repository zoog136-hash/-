extends "res://scripts/ui/original_ui/source_main_window_kit.gd"
## The original 523 몬스터 도감 window: MonsterBook_All (frame, 일반 도감 tab,
## title, close, guide) with its MonsterBook_CollectionView page. The book
## list is one MonsterBook_CollectionList row per current book of
## world.monsterbook523 (current stage, kill count and gauge); the info side
## shows the selected book's period, name, stage progress and the original
## 보상 받기 / 즉시 완료 buttons, which run the existing
## World.request_monsterbook_action (달성 기록 first when a stage is reached
## but not yet registered). 효과 정보 (Btn_InfoView) lists the stage options
## in the page's own ListView_Effect rows. The three Nd_Change_Tab tabs:
## 일반 도감 (books without a reset, Label_BasicGuide), 미션 도감 (the books
## whose MonsterBook.ResetType resets them, Label_MissionGuide) and 도감
## 컬렉션 (the page's Nd_Effect: 컬렉션 효과 / 모든 몬스터 도감 보상 lists
## monsterbook523.all_effective_bonuses summed per bonus type,
## Label_CollectionGuide). 보상 (ListView_Reward) shows the current stage's
## original rewards in Common_Slot cells (item pictures; a tap opens the item
## information or names the reward). A second tap on the selected book opens
## its 스토리 page (Nd_Story: MonsterBook.StoryTitleDescID /
## StoryContentDescID, locked by Nd_Lock until a stage of StoryOpenLevel is
## claimed; TWILIGHT 근사(근거 약함): the original's opening control is not
## in the data, docs/original_ui523_approx.md). Not connected: the grade
## sidebar (ListView_Grade has no row prefab in the pack and MonsterBook
## GradeID has no names) and the representative-monster list (no level /
## spawn-area data for the NPC groups).
## Btn_Sort cycles 모두 보기 / 진행 중 / 완료 (TWILIGHT 근사(근거 약함): the
## original names only its first option; docs/original_ui523_approx.md).
const ROOT="UI/MonsterBook/MonsterBook_All.csb"
const PAGE="UI/MonsterBook/MonsterBook_CollectionView.csb"
const ROW="UI/MonsterBook/MonsterBook_CollectionList.csb"
const P="MonsterBook_CollectionView/"
const SLOT="UI/CommonUi/Common_Slot.csb"
const SLOT_EXCLUDED: Array[String]=["Nd_Grace","Nd_Properties","Nd_Properties_Smelt","Nd_Lock","Nd_Wrong","Sp_Select","Sp_Center","Sp_Left_Top","Sp_Left_Middle","Sp_Right_Top","Sp_Left_Bottom","Label_Center","Sp_Random","Sp_Choice","Sp_Infinity","Sp_Check","Img_Enchant","Sp_Pause","Btn_Probability","Btn_Detail","Nd_Collected"]
const SourceImages=preload("res://scripts/ui/source523_image_assets.gd")
const ITEM_REWARD: int=2
const EFFECT_STEP: float=20.0
var selected: int=0
var showing_effects: bool=false
var story_open: bool=false
const STATES: Array[String]=["모두 보기","진행 중","완료"]
var state: int=0
## basic (일반 도감) / mission (미션 도감) / collection (도감 컬렉션).
var page: String="basic"
const TABS={"basic":"Btn_MonsterBook","mission":"Btn_MonsterMission","collection":"Btn_MonsterCollection"}
const GUIDES={"basic":"Label_BasicGuide","mission":"Label_MissionGuide","collection":"Label_CollectionGuide"}
var _books: Array=[]

func required_members() -> Array[String]:
	return [ROOT,PAGE,ROW,SLOT]

func _root_member() -> String:
	return ROOT

func _service() -> Object:
	var owner: Object=world()
	return owner.get("monsterbook523") if owner!=null else null

func open(parent: Node) -> Dictionary:
	var service: Object=_service()
	if service==null or not service.loaded():return _fail("source_monsterbook_definitions_unavailable")
	return open_window(parent)

## The book's current stage: the first not yet claimed (else the last).
func _current_stage(id: int) -> Dictionary:
	var service: Object=_service()
	var progress: Dictionary=service.progress(id)
	var levels: Array=service.levels(id)
	for stage: Dictionary in levels:
		if not progress.get("claimed",[]).has(int(stage.ID)):return stage
	return levels[-1] if not levels.is_empty() else {}

## Every stage of the book claimed.
func _done(id: int) -> bool:
	var service: Object=_service()
	var claimed: Array=service.progress(id).get("claimed",[])
	for stage: Dictionary in service.levels(id):
		if not claimed.has(int(stage.ID)):return false
	return true

## The books the sort state shows (진행 중: not every stage claimed).
static func filtered(books: Array, done: Callable, state_index: int) -> Array:
	if state_index==0:return books
	return books.filter(func(book: Dictionary) -> bool:return bool(done.call(int(book.ID)))==(state_index==2))

func _cycle_state() -> Dictionary:
	if _dragged():return {"ok":true,"ignored_after_drag":true}
	state=(state+1)%STATES.size()
	return _stage()

func _count(id: int, stage: Dictionary) -> int:
	return int(_service().progress(id).get("counts",{}).get(str(int(stage.get("ID",0))),0))

func _description(table: String, id: int) -> String:
	var service: Object=_service()
	var raw: Dictionary=service.row(table,id)
	var desc: Dictionary=service.row("DescData_Korean",int(raw.get("DescID",0)))
	return str(desc.get("Description",raw.get("Name",str(id))))

static func _date(value: Dictionary) -> String:
	if value.is_empty():return "-"
	return "%04d.%02d.%02d %02d:%02d" % [int(value.Year),int(value.Month),int(value.Day),int(value.Hour),int(value.Minute)]

func _spec() -> Dictionary:
	var service: Object=_service()
	_books=filtered(tab_books(service.books(true),page),Callable(self,"_done"),state)
	var known: bool=false
	for book: Dictionary in _books:
		if int(book.ID)==selected:known=true
	if not known:selected=int(_books[0].ID) if not _books.is_empty() else 0
	var spec: Dictionary={}
	spec["Nd_TopMenu/Btn_Close"]={"activate":Callable(self,"_close_requested")}
	for key: String in TABS:
		var on: bool=key==page
		spec["Nd_Change_Tab/"+str(TABS[key])+"_On"]={"visible":on,"activate":Callable(self,"_select_page").bind(key)}
		spec["Nd_Change_Tab/"+str(TABS[key])+"_Off"]={"visible":not on,"activate":Callable(self,"_select_page").bind(key)}
		spec[str(GUIDES[key])]={"visible":on}
	for icon: String in ["Icon_New_Change","Icon_New_Change1","Icon_New_Change2"]:spec["Nd_Change_Tab/"+icon]={"visible":false}
	spec["Label_Event"]={"visible":false}
	spec[P+"Text_Notice"]={"visible":false}
	spec[P+"Nd_Story"]={"visible":false}
	spec[P+"Nd_Grade"]={"visible":false}
	var collection: bool=page=="collection"
	spec[P+"Nd_Effect"]={"visible":collection}
	spec[P+"Nd_Effect/Nd_Info_Effect/ListView_Effect/Panel_set"]={"visible":false}
	spec[P+"Nd_Monster_List"]={"visible":not collection}
	spec[P+"Nd_Monster_Info"]={"visible":not collection}
	if collection:
		spec[P+"Btn_Sort"]={"visible":false}
		spec[P+"Nd_Effect_Info"]={"visible":false}
		return spec
	spec[P+"Btn_Sort"]={"visible":true,"activate":Callable(self,"_cycle_state")}
	spec[P+"Btn_Sort/Text_Sort"]={"role":"source_text","text":STATES[state]}
	spec[P+"Nd_Monster_List/Text_Notice"]={"visible":_books.is_empty()}
	var info: String=P+"Nd_Monster_Info/"
	spec[info+"Text_Notice"]={"visible":selected==0}
	spec[info+"Nd_Info"]={"visible":selected!=0 and not showing_effects and not story_open}
	spec[P+"Nd_Effect_Info"]={"visible":selected!=0 and showing_effects and not story_open}
	spec[P+"Nd_Effect_Info/Btn_Back"]={"activate":Callable(self,"_toggle_effects")}
	spec[P+"Nd_Effect_Info/Nd_Info_Effect/ListView_Effect/Panel_set"]={"visible":false}
	spec[info+"Nd_Info/Btn_InfoView"]={"activate":Callable(self,"_toggle_effects")}
	if selected==0:return spec
	var book: Dictionary=service.row("MonsterBook",selected)
	var period: Dictionary=service.raw_period(selected)
	var live: Variant=world().get("monsterbook523_runtime")
	if live!=null and service.has_method("local_period"):period=service.local_period(selected,live.local.source_clock())
	var stage: Dictionary=_current_stage(selected)
	var level_id: int=int(stage.get("ID",0))
	var count: int=_count(selected,stage)
	spec[info+"Text_Time"]={"role":"source_text","text":"기간 : %s ~ %s" % [_date(period.get("StartDateTimeID",{})),_date(period.get("CountingEndDateTimeID",{}))]}
	spec[info+"Nd_Info/Text_Monster_Name"]={"role":"source_text","text":str(book.get("Name",""))}
	spec[info+"Nd_Info/Text_Progress"]={"role":"source_text","text":"%d단계 %s / %s" % [int(stage.get("Level",0)),_number(count),_number(int(stage.get("Amount",0)))]}
	spec[info+"Nd_Info/Nd_Reward/Text_Reward"]={"role":"source_text","text":"%d단계 보상" % int(stage.get("Level",0))}
	var claim: String=_claim_action(level_id)
	var can_claim: bool=not claim.is_empty()
	spec[info+"Nd_Info/Nd_Reward/Btn_Reward"]={"activate":Callable(self,"_request").bind(claim if can_claim else "claim",level_id),"displaystate":can_claim}
	spec[info+"Nd_Info/Nd_Reward/Btn_Reward/Normal"]={"visible":can_claim}
	spec[info+"Nd_Info/Nd_Reward/Btn_Reward/Disabled"]={"visible":not can_claim}
	var instant: bool=int(stage.get("CurrencyCost",0))>0
	var can_instant: bool=instant and str(world().call("monsterbook_action_status","instant",selected,level_id)).is_empty()
	spec[info+"Nd_Info/Nd_Reward/Nd_Complete"]={"visible":instant}
	spec[info+"Nd_Info/Nd_Reward/Nd_Complete/Btn_Complete"]={"activate":Callable(self,"_request").bind("instant",level_id),"displaystate":can_instant}
	spec[info+"Btn_Complete/Normal"]={"visible":can_instant}
	spec[info+"Btn_Complete/Disabled"]={"visible":not can_instant}
	_story_spec(spec,book)
	spec[P+"Nd_Effect_Info/Text_SubTitle"]={"role":"source_text","text":"[%02d단계] %s" % [int(stage.get("Level",0)),str(book.get("Name",""))]}
	return spec

## 스토리 (Nd_Story): the book's original story, open once a claimed stage
## reaches StoryOpenLevel.
func story_unlocked(id: int) -> bool:
	var service: Object=_service()
	var claimed: Array=service.progress(id).get("claimed",[])
	var need: int=int(service.row("MonsterBook",id).get("StoryOpenLevel",0))
	for stage: Dictionary in service.levels(id):
		if claimed.has(int(stage.ID)) and int(stage.get("Level",0))>=need:return true
	return need<=0

func _story_spec(spec: Dictionary, book: Dictionary) -> void:
	var s: String=P+"Nd_Story/"
	var open: bool=story_unlocked(selected)
	spec[P+"Nd_Story"]={"visible":story_open}
	spec[s+"Btn_Close"]={"activate":Callable(self,"_toggle_story")}
	spec[s+"Text_StoryTitle"]={"role":"source_text","text":_desc(int(book.get("StoryTitleDescID",0)),str(book.get("Name","")))}
	spec[s+"Nd_Lock"]={"visible":not open}
	spec[s+"Nd_Lock/Text_Lock"]={"role":"source_text","text":"도감 %d단계 달성 시 스토리가 개방됩니다." % int(book.get("StoryOpenLevel",0))}
	spec[s+"ListView_Story"]={"visible":open}
	spec[s+"ListView_Story/Text_Dsc"]={"role":"source_text","text":_desc(int(book.get("StoryContentDescID",0)),"")}
	spec[s+"Nd_MonsterList"]={"visible":false}

func _desc(desc_id: int, fallback: String) -> String:
	var desc: Dictionary=_service().row("DescData_Korean",desc_id)
	return str(desc.get("Description",fallback))

func _toggle_story() -> Dictionary:
	if _dragged():return {"ok":true,"ignored_after_drag":true}
	story_open=not story_open and selected!=0
	showing_effects=false
	return _stage()

## The stage's rewards: title, amount and the item class (items only).
func reward_views(stage: Dictionary) -> Array:
	var views: Array=[]
	for reward: Dictionary in stage.get("rewards",[]):
		var item: bool=int(reward.get("RewardTypeID",0))==ITEM_REWARD
		var class_id: int=int(reward.get("RewardClassID",0)) if item else 0
		var title: String=_description("ItemClass",class_id) if item else _description("RewardType",int(reward.get("RewardTypeID",0)))
		views.append({"title":title,"amount":int(reward.get("Amount",0)),"class_id":class_id})
	return views

func _reward_pressed(view: Dictionary) -> Dictionary:
	if _dragged():return {"ok":true,"ignored_after_drag":true}
	if int(view.class_id)>0:return _open_item_info(int(view.class_id))
	_message("%s ×%s" % [str(view.title),_number(int(view.amount))])
	return {"ok":true,"reward":view}

func _fill_rewards(root: Node2D, out: Dictionary) -> Dictionary:
	var views: Array=reward_views(_current_stage(selected))
	var rows: Array=[]
	for view: Dictionary in views:
		var spec: Dictionary={"Sp_IconSample":{"role":"source_asset_slot","visible":false},
			"Text_Amount":{"role":"source_text","text":_number(int(view.amount)),"visible":int(view.amount)>1},
			"Btn":{"activate":Callable(self,"_reward_pressed").bind(view)}}
		for name: String in SLOT_EXCLUDED:spec[name]={"exclude":true}
		rows.append({"member":SLOT,"spec":spec})
	var placed: Dictionary=_fill_list(root,out,P+"Nd_Monster_Info/Nd_Info/Nd_Reward/ListView_Reward",rows,NAN,true)
	if not placed.get("ok",false):return placed
	var pictures: int=0
	for index: int in range(rows.size()):
		var id: int=int(views[index].class_id)
		var icon: Dictionary=_locate(placed.scenes[index],placed.outs[index],"Sp_IconSample")
		if id>0 and icon.get("ok",false) and _show_item_icon(icon.player,icon.offset,SourceImages.describe_item_class(id,str(views[index].title))):pictures+=1
	return {"ok":true,"rows":rows.size(),"pictures":pictures}

## register first, then claim (the existing action order).
func _claim_action(level_id: int) -> String:
	for action: String in ["register","claim"]:
		if str(world().call("monsterbook_action_status",action,selected,level_id)).is_empty():return action
	return ""

## The books of a tab: 미션 도감 lists the books that reset (ResetType != 0).
static func tab_books(books: Array, tab: String) -> Array:
	if tab=="collection":return []
	return books.filter(func(book: Dictionary) -> bool:return (int(book.get("ResetType",0))!=0)==(tab=="mission"))

func _select_page(key: String) -> Dictionary:
	if _dragged():return {"ok":true,"ignored_after_drag":true}
	if key==page:return {"ok":true,"same_tab":true}
	page=key
	selected=0
	showing_effects=false
	story_open=false
	return _stage()

## 도감 컬렉션: every effective stage option of every book (the service's own
## all_effective_bonuses at the runtime's clock), summed per bonus type.
func collection_rows() -> Array:
	var service: Object=_service()
	var live: Variant=world().get("monsterbook523_runtime")
	# The same clock the combat stats read (monsterbook523_runtime.clock_authority).
	var clock: String=""
	if live!=null and live.clock_authority.is_valid():
		var value: Variant=live.clock_authority.call()
		if value is String:clock=value
	var sums: Dictionary={}
	var order: Array=[]
	if not clock.is_empty():
		for raw: Dictionary in service.all_effective_bonuses(clock):
			var type_id: int=int(raw.get("BonusTypeID",0))
			if not sums.has(type_id):
				sums[type_id]=0
				order.append(type_id)
			sums[type_id]=int(sums[type_id])+int(raw.get("Value",0))
	var rows: Array=[]
	for type_id: int in order:
		var type: Dictionary=service.row("BonusType",type_id)
		var unit: Dictionary=service.row("Unit",int(type.get("UnitID",0)))
		rows.append({"title":_description("BonusType",type_id),"value":"%s%s" % [str(sums[type_id]),str(unit.get("Name",""))]})
	return rows

func _fill_collection(root: Node2D, out: Dictionary) -> Dictionary:
	var specs: Array=[]
	for row: Dictionary in collection_rows():
		specs.append({"Panel_set/Text_Title":{"role":"source_text","text":str(row.title)},
			"Panel_set/Text_Effect":{"role":"source_text","text":str(row.value),"visible":true}})
	if specs.is_empty():
		specs.append({"Panel_set/Text_Title":{"role":"source_text","text":"적용 중인 도감 효과가 없습니다."},"Panel_set/Text_Effect":{"visible":false}})
	var located: Dictionary=_locate(root,out,P+"Nd_Effect")
	if not located.get("ok",false):return located
	var repeated: Dictionary=_repeat_template(located.player,PAGE,"Nd_Effect/Nd_Info_Effect/ListView_Effect/Panel_set",specs,EFFECT_STEP,Vector2.ZERO,18)
	if not repeated.get("ok",false):return repeated
	return {"ok":true,"page":page,"collection_rows":int(repeated.rows)}

func _fill(root: Node2D, out: Dictionary) -> Dictionary:
	if page=="collection":return _fill_collection(root,out)
	var rows: Array=[]
	for book: Dictionary in _books:
		var id: int=int(book.ID)
		var stage: Dictionary=_current_stage(id)
		var amount: int=maxi(1,int(stage.get("Amount",1)))
		var count: int=_count(id,stage)
		var on: bool=id==selected
		rows.append({"member":ROW,"spec":{"Panel/Btn_Normal":{"visible":not on,"activate":Callable(self,"_select").bind(id)},
			"Panel/Btn_Pressed":{"visible":on,"activate":Callable(self,"_toggle_story")},
			"Panel/Label_Title":{"role":"source_text","text":"[%d단계] %s" % [int(stage.get("Level",0)),str(book.get("Name",""))]},
			"Panel/Label_Num":{"role":"source_text","text":"%s / %s" % [_number(mini(count,amount)),_number(amount)]},
			"Panel/Gauge":{"role":"source_percent","percent":clampf(100.0*float(count)/float(amount),0.0,100.0)},
			"Panel/Label_Day":{"visible":false},"Panel/Label_Time":{"visible":false},"Panel/Icn_Join":{"visible":false}}})
	var listed: Dictionary=_fill_list(root,out,P+"Nd_Monster_List/ListView_Folders",rows)
	if not listed.get("ok",false):return listed
	var rewards: int=0
	if selected!=0 and not showing_effects and not story_open:
		var filled: Dictionary=_fill_rewards(root,out)
		if not filled.get("ok",false):return filled
		rewards=int(filled.rows)
	var effects: int=0
	if selected!=0 and showing_effects:
		var specs: Array=[]
		var service: Object=_service()
		for raw: Dictionary in _current_stage(selected).get("bonuses",[]):
			var type: Dictionary=service.row("BonusType",int(raw.BonusTypeID))
			var unit: Dictionary=service.row("Unit",int(type.get("UnitID",0)))
			specs.append({"Panel_set/Text_Title":{"role":"source_text","text":_description("BonusType",int(raw.BonusTypeID))},
				"Panel_set/Text_Effect":{"role":"source_text","text":"%s%s" % [str(raw.Value),str(unit.get("Name",""))],"visible":true}})
		var located: Dictionary=_locate(root,out,P+"Nd_Effect_Info")
		if not located.get("ok",false):return located
		var repeated: Dictionary=_repeat_template(located.player,PAGE,"Nd_Effect_Info/Nd_Info_Effect/ListView_Effect/Panel_set",specs,EFFECT_STEP,Vector2.ZERO,18)
		if not repeated.get("ok",false):return repeated
		effects=int(repeated.rows)
	return {"ok":true,"page":page,"books":_books.size(),"selected":selected,"effects":effects,"rewards":rewards,"story_open":story_open,"showing_effects":showing_effects}

func _select(id: int) -> Dictionary:
	if _dragged():return {"ok":true,"ignored_after_drag":true}
	selected=id
	showing_effects=false
	story_open=false
	return _stage()

func _toggle_effects() -> Dictionary:
	showing_effects=not showing_effects
	story_open=false
	return _stage()

func _request(action: String, level_id: int) -> Dictionary:
	var outcome: Dictionary=world().call("request_monsterbook_action",action,selected,level_id)
	_message(str(outcome.get("message","처리를 완료하지 못했습니다.")))
	_stage()
	return outcome
