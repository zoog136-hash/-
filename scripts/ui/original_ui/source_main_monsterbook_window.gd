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
## in the data, docs/original_ui523_approx.md). 등급 (Nd_Grade/ListView_Grade):
## one MonsterBook_Class row per grade (전체 + Grade.ID 32/5/4/3/2/1, named
## by Grade.DescID 신화/전설/영웅/희귀/고급/일반 as the prefab's Node_* texts)
## filters the book list by MonsterBook.GradeID. The story page's 도감 달성
## 가능 대표 몬스터 (Nd_Story/Nd_MonsterList) lists MonsterBook_MonsterList
## rows: MonsterBook.NpcGroupID -> NpcClassForNpcGroup ->
## NpcRepresentativeSpawnView (NpcLevel, NpcSpawnPackID) ->
## NpcSpawnPackTerritory -> Territories, named by NpcClass.DescId and
## Territories.DescID. Both row members exist only in the complete original
## pack (current523_monsterbook_rows_index.json); without it both stay hidden.
## TWILIGHT 해석: the grade row order (전체, then highest grade first), rows
## with the same name/level/place shown once, the first named territory of a
## spawn pack, and the list shown while the story itself is locked.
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
const COMPLETE=preload("res://scripts/ui/original_ui/source_complete_ui_scope.gd")
const SOURCE=preload("res://scripts/resources/current523_definition_rows.gd")
const ROWS_INDEX="res://data/ui/current523_monsterbook_rows_index.json"
const GRADE_ROW="UI/MonsterBook/MonsterBook_Class.csb"
const MONSTER_ROW="UI/MonsterBook/MonsterBook_MonsterList.csb"
## Grade.ID -> MonsterBook_Class label node (Grade.DescID 3922 일반, 3921
## 고급, 3920 희귀, 3919 영웅, 3918 전설, 108052 신화; 0 = 전체).
const GRADE_NODES={0:"Node_All",32:"Node_Myth",5:"Node_Epic",4:"Node_Legend",3:"Node_Unique",2:"Node_Rare",1:"Node_Common"}
const GRADE_ORDER: Array[int]=[0,32,5,4,3,2,1]
const GRADE_EXTRA: Array[String]=["Node_Change","Icon_New"]
## 0 = 전체, else the Grade.ID shown.
var grade: int=0
var _rows_pack: RefCounted
var _rows_pack_read: bool=false
var _monsters: Dictionary={}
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

## The grade and representative-monster rows: from the window's own pack
## when it carries them, else from the scoped complete original pack.
func _pack_for(member: String) -> RefCounted:
	if member!=GRADE_ROW and member!=MONSTER_ROW:return _pack
	if _pack.manifest.get("scenes",{}).has(member):return _pack
	return _row_pack() if _row_pack()!=null else _pack

func _row_pack() -> RefCounted:
	if not _rows_pack_read:
		_rows_pack_read=true
		var pack: RefCounted=COMPLETE.open_selected(ROWS_INDEX)
		if pack!=null and pack.manifest.get("scenes",{}).has(GRADE_ROW) and pack.manifest.get("scenes",{}).has(MONSTER_ROW):_rows_pack=pack
	return _rows_pack

## The grade and monster row members can be read.
func rows_available() -> bool:
	var scenes: Dictionary=_pack.manifest.get("scenes",{}) if _pack!=null else {}
	return (scenes.has(GRADE_ROW) and scenes.has(MONSTER_ROW)) or _row_pack()!=null

## The books of one grade (0: every grade).
static func grade_books(books: Array, grade_id: int) -> Array:
	if grade_id==0:return books
	return books.filter(func(book: Dictionary) -> bool:return int(book.get("GradeID",0))==grade_id)

## A grade checkbox (its toggled state is not the filter: the tapped grade
## is, as a radio group).
func _grade_pressed(_checked: bool, grade_id: int) -> Dictionary:
	return _select_grade(grade_id)

func _select_grade(grade_id: int) -> Dictionary:
	if _dragged():return {"ok":true,"ignored_after_drag":true}
	if grade_id==grade:return {"ok":true,"same_grade":true}
	grade=grade_id
	selected=0
	showing_effects=false
	story_open=false
	return _stage()

func _build_grade(grade_id: int, key: String) -> Dictionary:
	var on: bool=grade_id==grade
	var spec: Dictionary={"CB_Class_All":{"role":"checkbox","selected":on,"activate":Callable(self,"_grade_pressed").bind(grade_id)}}
	for id: int in GRADE_NODES:
		var node: String=str(GRADE_NODES[id])
		spec["CB_Class_All/"+node]={"visible":id==grade_id and not on}
		spec["CB_Class_All/"+node+"_On"]={"visible":id==grade_id and on}
	for name: String in GRADE_EXTRA:spec[name]={"exclude":true}
	return {"member":GRADE_ROW,"spec":spec}

## 도감 달성 가능 대표 몬스터 of one book: [{name, level, place}] in table
## order (see the header for the chain), read once per book.
func representative_monsters(book_id: int) -> Array:
	if _monsters.has(book_id):return _monsters[book_id]
	var rows: Array=[]
	var group: int=int(_service().row("MonsterBook",book_id).get("NpcGroupID",0))
	if group>0 and not SOURCE.identity().is_empty():
		var seen: Dictionary={}
		for member: Dictionary in SOURCE.related("NpcClassForNpcGroup","NpcGroupID",group):
			var class_id: int=int(member.get("NpcClassID",0))
			for spawn: Dictionary in SOURCE.related("NpcRepresentativeSpawnView","NpcClassID",class_id):
				var name: String=_source_text(int(_source_row("NpcClass",class_id).get("DescId",0)))
				if name.is_empty():continue
				var place: String=""
				for link: Dictionary in SOURCE.related("NpcSpawnPackTerritory","NpcSpawnPackID",int(spawn.get("NpcSpawnPackID",0))):
					place=_source_text(int(_source_row("Territories",int(link.get("TerritoriesID",0))).get("DescID",0)))
					if not place.is_empty():break
				var level: int=int(spawn.get("NpcLevel",0))
				var key: String="%s|%d|%s" % [name,level,place]
				if seen.has(key):continue
				seen[key]=true
				rows.append({"name":name,"level":level,"place":place})
	_monsters[book_id]=rows
	return rows

static func _source_row(table: String, id: int) -> Dictionary:
	if id<=0:return {}
	var matches: Array[Dictionary]=SOURCE.related(table,"ID",id)
	return matches[0] if matches.size()==1 else {}

static func _source_text(desc_id: int) -> String:
	return str(_source_row("DescData_Korean",desc_id).get("Description",""))

func _build_monster(row: Dictionary, key: String) -> Dictionary:
	var out: Dictionary={}
	var built: Dictionary=_scene_of(MONSTER_ROW,{"Panel/Label_Name":{"role":"source_text","text":str(row.name)},
		"Panel/Label_Lv":{"role":"source_text","text":"Lv.%d" % int(row.level)},
		"Panel/Label_Place":{"role":"source_text","text":str(row.place)}},out,key)
	if not built.get("ok",false):return built
	built["origin"]=_row_geometry(MONSTER_ROW).origin
	return built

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
	var rows: bool=rows_available()
	if not rows:grade=0
	_books=filtered(grade_books(tab_books(service.books(true),page),grade),Callable(self,"_done"),state)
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
	var collection: bool=page=="collection"
	spec[P+"Nd_Grade"]={"visible":rows and not collection}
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
	spec[s+"Nd_MonsterList"]={"visible":rows_available() and not representative_monsters(selected).is_empty()}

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
	var grades: int=0
	if rows_available():
		var grade_rows: Array=[]
		for id: int in GRADE_ORDER:grade_rows.append(_build_grade(id,""))
		var placed: Dictionary=_fill_list(root,out,P+"Nd_Grade/ListView_Grade",grade_rows)
		if not placed.get("ok",false):return placed
		grades=int(placed.rows)
	var monsters: int=0
	if story_open and selected!=0 and rows_available():
		var entries: Array=representative_monsters(selected)
		if not entries.is_empty():
			var shown: Dictionary=_virtual_list(root,out,P+"Nd_Story/Nd_MonsterList/ListView_MonsterList",entries,_row_geometry(MONSTER_ROW).size,_build_monster)
			if not shown.get("ok",false):return shown
			monsters=entries.size()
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
	return {"ok":true,"page":page,"books":_books.size(),"selected":selected,"effects":effects,"rewards":rewards,"story_open":story_open,"showing_effects":showing_effects,"grade":grade,"grades":grades,"monsters":monsters}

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
