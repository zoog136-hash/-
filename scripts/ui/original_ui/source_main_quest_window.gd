extends RefCounted
## The original 523 quest window: Quest_All (frame, tabs, title, close) with
## its Quest_Tab_Main page. The quest list is one original row scene per quest
## (Quest_List_Reward when it can be received, Quest_List_Progress while it is
## not yet available, Quest_List_Complete when done) stacked in the page's
## ListView, the way the client fills it. The detail side shows the selected
## quest's goals, story and original reward slots (Quest_Slot_Set).
## quest_service and the World claim handler keep every rule, reward and save.
## With quest_service.text_page (the resident text model) the list is every
## quest of the tab's selected chapter (acceptable first, then waiting, then
## completed), mounted a screen at a time; only the selected quest's full
## record is read for its goals and reward pictures (no category-wide decode
## or reward planning).
## Original grouping (audit 2026-12-10 A3, A7, A8; QuestView/QuestLevel via
## quest_view_flags523): the 메인 and 서브 tabs list one QuestLevel chapter at a
## time, picked from Quest_Tab_Main's Nd_Button list of Quest_List_Button rows
## (QuestLevel DescID text, Sp_Lock below MinLevel). bHideUntilGetReward
## quests stay out of the list until done, and a quest of a ServerLimitSetID
## lists only on a server of its set (the crafting rule,
## patch523_rules_projection._server_set_state). CannotReveal is not a list
## rule: 207 of the 545 daily requests (판도라의 부탁 …) carry it, so it cannot
## mean "not listed". Display only: quest_service and source_quest523.gate
## decide acceptance and completion as before.
## A row that can be accepted shows the receive button (수락 = 즉시 완료, the
## existing World claim); the detail shows text_page's status, repeat cycle
## included (#658), and an empty tab shows quest_service.problem (#653).
## A press changes only what it touched (_update_in_place): the rows whose
## quest or selection changed, the detail texts, the reward slots and the tab
## marks. Another tab or chapter mounts its page again.
const Scene=preload("res://scripts/ui/original_ui/sprite_scene.gd")
const InventoryImages=preload("res://scripts/ui/original_ui/source_main_inventory_images.gd")
const RoutinePage=preload("res://scripts/ui/original_ui/source_main_routine_page.gd")
## 업적 tab: the level growth rewards (former 96레벨 보상 screen, world.growth96).
const GrowthRows=preload("res://scripts/progression/growth96_achievements.gd")
const QuestSource=preload("res://scripts/quests/source_quest523.gd")
const ORIM_GOALS=preload("res://scripts/orim523/orim523_goals.gd")
const FLAGS=preload("res://scripts/quests/quest_view_flags523.gd")
const ANGLING=preload("res://scripts/content523/angling_removed523.gd")
const SERVER_PROFILE=preload("res://scripts/loot/current523_server_profile.gd")
const CRAFT_APPROX=preload("res://scripts/crafting/patch523_craft_approx.gd")
const SOURCE=preload("res://scripts/resources/current523_definition_rows.gd")
const ROOT="UI/Quest/Quest_All.csb"
const TAB_MAIN="UI/Quest/Quest_Tab_Main.csb"
const ROW_REWARD="UI/Quest/Quest_List_Reward.csb"
const ROW_PROGRESS="UI/Quest/Quest_List_Progress.csb"
const ROW_COMPLETE="UI/Quest/Quest_List_Complete.csb"
const SLOT_SET="UI/Quest/Quest_Slot_Set.csb"
const SLOT="UI/CommonUi/Common_Slot.csb"
const CHAPTER_ROW="UI/Quest/Quest_List_Button.csb"
## Quest_Tab_Main Nd_Button/ListView and the Quest_List_Button nodes.
const CHAPTER_LIST=904
const CHAPTER={"panel":156,"normal":3340,"normal_img":3844,"normal_label":3392,"pressed":1772,"pressed_img":2188,"pressed_label":1824,"lock":988,"new":612,"event":220}
## Quest_List_Button panel height and the list's itemMargin (5).
const CHAPTER_HEIGHT: float=62.0
const CHAPTER_GAP: float=5.0
## Tabs whose quests carry QuestLevel chapters (TypeID 1 메인, 3 일반).
const CHAPTER_TABS: Array[String]=["main","common"]
const RETIRED=preload("res://scripts/loot/retired_runtime_items523.gd")
const RewardInfo=preload("res://scripts/ui/original_ui/source_reward_item_info.gd")
const Choices=preload("res://scripts/ui/patch523_reward_choice.gd")
const IconScenes=preload("res://scripts/ui/original_ui/source_native_icon_scenes.gd")
const GoalRow=preload("res://scripts/ui/original_ui/source_text.gd")
const ItemIdentity=preload("res://scripts/ui/source523_item_identity.gd")
const TextWrap=preload("res://scripts/ui/original_ui/source_text_wrap.gd")
const IMAGES=preload("res://scripts/ui/source523_image_assets.gd")
const Kit=preload("res://scripts/ui/original_ui/source_main_window_kit.gd")
## AssetView pictures of the rewards that are no item. Their Reward row names
## the Icon row as RewardClassID: every Exp row 281 (Item/exp_on.png), Einasad
## 1859 (Item/BlessPoint.png; its class 7049 is the item with that same icon).
const REWARD_ASSETS={"Exp":649,"Einasad":3773}
const MAIN_PROJECT=1728
const CLOSE=2412
const TITLE=3176
const ROOT_SCOPE: Array[int]=[32064,31608,28632,26500,25048,22696,21288,18928,17520,2412,3176,2092,MAIN_PROJECT]
## Tab buttons: [on, off] per TWILIGHT quest category; "mission" is the 523
## routine tab (Btn_Mission_On/Off, ProjectNode 1000, world.routines).
const TABS={"main":[26500,25048],"common":[22696,21288],"achievement":[18928,17520],"mission":[15168,13764]}
const TAB_LABELS={26500:26952,25048:25100,22696:23148,21288:21340,18928:19380,17520:17572,15168:15620,13764:13816}
## Icon of each tab button (the "on" buttons add their underline Img_On) and
## the tab's new mark, shown while the tab has something to receive.
const TAB_ART: Array[int]=[27408,26556,25428,23476,22752,21668,19708,18984,17900,15948,15224,14144]
const TAB_NEW={"main":24716,"common":20956,"achievement":17188,"mission":13432}
## Btn_Move "혈맹 바로가기": opens the game's 혈맹 window.
const CLAN_MOVE=3724
const CLAN_MOVE_ART: Array[int]=[3772,3820]
## Quest_Tab_Main nodes.
const PAGE_SCOPE: Array[int]=[8084,7696,7308,6904,6444,5564,5124,4312,3984,3636,3380,2756,2332,1912,1284,172]
const GOAL_TEXT=5616
const STORY_TEXT=4364
const DETAIL_TITLE=6444
const REWARD_TITLE=3636
const LIST=1912
const NOTICE=172
const NOTICE_TEXT=224
## Quest_All ProjectNode 1256 (Quest_Tab_Achievement): the 업적 page has no
## chapter list, its quest list is 662 wide. The same nodes as the main page's.
const TAB_ACHIEVEMENT="UI/Quest/Quest_Tab_Achievement.csb"
const ACHIEVEMENT_PROJECT=1256
const MAIN_PAGE={"member":TAB_MAIN,"project":MAIN_PROJECT,"scope":PAGE_SCOPE,"goals":5564,"goal":GOAL_TEXT,"stories":4312,"story":STORY_TEXT,"title":DETAIL_TITLE,"reward_title":REWARD_TITLE,"slots":3380,"list":LIST,"notice":NOTICE,"notice_text":NOTICE_TEXT,"chapters":CHAPTER_LIST,"gap":0.0}
const ACHIEVEMENT_PAGE={"member":TAB_ACHIEVEMENT,"project":ACHIEVEMENT_PROJECT,"scope":[8384,7996,7608,7204,6744,5864,5424,4616,4288,3940,3684,3060,2636,2256,176],"goals":5864,"goal":5916,"stories":4616,"story":4668,"title":6744,"reward_title":3940,"slots":3684,"list":2256,"notice":176,"notice_text":232,"chapters":0,"gap":2.0}
const REWARD_SLOTS: Array[int]=[1200,900,660,420,136]
const SLOT_ICON=15012
## ListView_QuestInfo_01 itemMargin: a quest's goals are one Text row each.
const GOAL_GAP: float=2.0
const SLOT_BUTTON=15728
const SLOT_BACKGROUND=15316
const SLOT_AMOUNT=6880
## Row nodes per original row member: panel, label, normal/pressed buttons,
## receive button, new mark.
const ROWS={
	ROW_REWARD:{"panel":196,"label":6024,"icon":5584,"bg":6496,"normal":4872,"pressed":3924,"receive":616,"new":276,"select":3972},
	ROW_PROGRESS:{"panel":192,"label":5728,"icon":5292,"bg":6200,"normal":4580,"pressed":3584,"receive":268,"new":-1,"select":3632},
	ROW_COMPLETE:{"panel":160,"label":3932,"icon":3492,"bg":4404,"normal":2780,"pressed":1784,"receive":628,"new":236,"complete":1380,"select":1832},
}
## Fx_Quest_Select, the mark of the selected row (in its Btn_Pressed).
const SELECT_SCOPE: Array[int]=[136,948,564,196]
const ROW_HEIGHT: float=80.0
const LIST_SIZE:=Vector2(450,460)
const ROW_OVERSCAN: int=1
signal closed
var _pack: RefCounted
var _hud: WeakRef
var _world: WeakRef
var _claim: Callable
var _scene: Node2D
var _page: Node2D
var _rows_content: Node2D
var _quest_rows: Array[Dictionary]=[]
var _row_scenes: Dictionary={}
var _row_window: Vector2i=Vector2i.ZERO
var _category: String="main"
## Selected QuestLevel chapter of a CHAPTER_TABS tab (0: the player's band).
var _chapter: int=0
var _chapter_rows: Array[Dictionary]=[]
var _server_memo: Dictionary={}
var _chapter_buttons: bool=false
var _selected_id: String=""
var _scroll: float=0.0
var _scroll_min: float=0.0
var _drag: bool=false
var _parent: WeakRef
## The mounted page (MAIN_PAGE or ACHIEVEMENT_PAGE), its category, and the
## rewards its slots show.
var _layout: Dictionary=MAIN_PAGE
var _staged: String=""
var _shown_rewards: Array[Dictionary]=[]
## Set when the quests may have changed, not only the selection.
var _rows_dirty: bool=false
## Tab -> has something to receive, read once until the quests change.
var _tab_memo: Dictionary={}
## The 미션 tab page, or null when its original members are not in the pack.
var _routine_page: RefCounted
## Opened from the 오림의 흔적 page: its six achievements lead the list, and the
## X or the back key goes back there.
var _orim: bool=false
var _go_back: Callable=Callable()
var _empty_memo: Dictionary={}
var _refresh_pending: bool=false
var _refresh_generation: int=0
var _refresh_tree: WeakRef
var _refresh_callback: Callable

func configure(pack: RefCounted, hud: Node) -> Dictionary:
	for member: String in [ROOT,TAB_MAIN,ROW_REWARD,ROW_PROGRESS,ROW_COMPLETE,SLOT_SET]:
		if not pack.manifest.get("scenes",{}).has(member):return {"ok":false,"handled":false,"code":"source_quest_window_member_missing","member":member}
	_pack=pack
	_hud=weakref(hud)
	# Without Quest_List_Button a tab lists all its quests (no chapter buttons).
	_chapter_buttons=pack.manifest.get("scenes",{}).has(CHAPTER_ROW)
	var page=RoutinePage.new()
	_routine_page=page if page.configure(pack,hud,Callable(self,"refresh")).get("ok",false) else null
	return {"ok":true,"configured":true,"mission_tab":_routine_page!=null}

func has_mission_tab() -> bool:
	return _routine_page!=null

## Select before the workspace mounts. Avoid building the previous tab first.
func prepare_board_mission(type_id: int) -> bool:
	if is_open() or not has_mission_tab() or type_id not in [4,5]:return false
	_category="mission"
	_routine_page._select_type(type_id)
	return true

## The next opening shows the 업적 tab for 오림의 흔적; `back` is called when the
## player closes it again.
func prepare_orim(back: Callable) -> bool:
	if is_open():return false
	_category="achievement"
	_selected_id=""
	_scroll=0.0
	_orim=true
	_go_back=back
	return true

## The window could not open: the next opening is an ordinary one.
func forget_orim() -> void:
	_orim=false
	_go_back=Callable()

func returns() -> bool:
	return is_open() and _go_back.is_valid()

## {offered, claimable}: whether the quest list has the six achievements, and
## whether one of them that gives something can be received now (quest_service's
## own gate).
func orim_offer(world: Object) -> Dictionary:
	var service: Variant=world.get("quest_service")
	if not service is Object or service.get("source")==null or not service.get("index") is Dictionary:return {"offered":false,"claimable":false}
	var context: Dictionary=_gate_context(world,service)
	var now: int=int(Time.get_unix_time_from_system())
	var offered: bool=false
	for id: int in ORIM_GOALS.QUESTS:
		var quest: Dictionary=service.index.get(ORIM_GOALS.quest_key(id),{})
		if quest.is_empty() or not _listed(world,id,false):continue
		offered=true
		if not bool(service.get("save_blocked")) and not service.done(str(quest.id),now) and service.source.gate(quest,context,service.claimed,now).is_empty() and not _empty(service,id):return {"offered":true,"claimable":true}
	return {"offered":offered,"claimable":false}

func is_open() -> bool:
	return is_instance_valid(_scene) and not _scene.is_queued_for_deletion()

func open(parent: Node, world: Node, claim: Callable) -> Dictionary:
	if not is_instance_valid(parent) or not is_instance_valid(world):return _fail("source_quest_window_host_unavailable")
	_cancel_pending_refresh()
	_parent=weakref(parent)
	_world=weakref(world)
	_claim=claim
	_tab_memo.clear()
	return _stage()

func refresh() -> Dictionary:
	if not is_open():return {"ok":true,"handled":false}
	_mark_changed()
	if _refresh_pending or _update_in_place():return {"ok":true,"handled":true,"member":ROOT,"category":_category,"rows":_quest_rows.size(),"selected_id":_selected_id}
	return _stage()

func _mark_changed() -> void:
	_rows_dirty=true
	_tab_memo.clear()

func close() -> void:
	if is_open():forget_orim()
	_cancel_pending_refresh()
	var previous: Node2D=_scene
	_scene=null
	_page=null
	_rows_content=null
	_clear_row_window()
	if is_instance_valid(previous) and not previous.is_queued_for_deletion():
		previous.hide()
		previous.queue_free()

func blocks_point(_point: Vector2) -> bool:
	return is_open()

func _rows() -> Array[Dictionary]:
	var shown: Array[Dictionary]=_tab_rows()
	if not _orim or _category!="achievement":return shown
	var first: Array[Dictionary]=[]
	var rest: Array[Dictionary]=[]
	for row: Dictionary in shown:(first if int(row.get("source_id",0)) in ORIM_GOALS.QUESTS else rest).append(row)
	first.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:return int(a.source_id)<int(b.source_id))
	first.append_array(rest)
	return first

func _tab_rows() -> Array[Dictionary]:
	var shown: Array[Dictionary]=[]
	var world: Object=_world.get_ref() if _world!=null else null
	if world==null:return shown
	var service: Variant=world.get("quest_service")
	if service!=null and service.has_method("text_page"):return _with_growth(world,_text_rows(world,service))
	if service==null or not service.has_method("entries"):return _with_growth(world,shown)
	var auto: Variant=world.get("quest_auto")
	if auto!=null and auto.has_method("refresh_context"):auto.refresh_context(world)
	var ready: Array[Dictionary]=[]
	var waiting: Array[Dictionary]=[]
	var done: Array[Dictionary]=[]
	var offered: Array=service.entries_for_category(int(world.get("level")),world.get("inventory"),_category) if service.has_method("entries_for_category") else service.entries(int(world.get("level")),world.get("inventory"))
	var open: Dictionary={}
	for quest: Dictionary in offered:
		if quest.has("source_id") and str(quest.get("category",""))==_category and _receivable(quest):open[_quest_chapter(int(quest.source_id))]=true
	var chapter: int=_current_chapter(world,service,open)
	for quest: Dictionary in offered:
		if not quest.has("source_id") or str(quest.get("category",""))!=_category:continue
		if not _listed(world,int(quest.source_id),bool(quest.get("completed",false))):continue
		if chapter>0 and _quest_chapter(int(quest.source_id))!=chapter:continue
		if bool(quest.get("completed",false)):done.append(quest)
		elif _receivable(quest):ready.append(quest)
		else:waiting.append(quest)
	# Receivable first, then the next ones still waiting, then finished ones.
	for group: Array[Dictionary] in [ready,waiting,done]:shown.append_array(group)
	return _with_growth(world,shown)

## 업적 tab: the growth reward rows join the list (receivable ones first, then
## the next one still waiting; received ones after the other rows).
func _with_growth(world: Object, shown: Array[Dictionary]) -> Array[Dictionary]:
	if _category!="achievement":return shown
	var ready: Array[Dictionary]=[]
	var waiting: Array[Dictionary]=[]
	var done: Array[Dictionary]=[]
	for row: Dictionary in GrowthRows.rows(world.get("growth96")):
		if bool(row.completed):done.append(row)
		elif _receivable(row):ready.append(row)
		elif waiting.is_empty():waiting.append(row)
	var merged: Array[Dictionary]=[]
	merged.append_array(ready)
	var unfinished: Array[Dictionary]=[]
	var finished: Array[Dictionary]=[]
	for row: Dictionary in shown:
		if bool(row.get("completed",false)):finished.append(row)
		elif _receivable(row):merged.append(row)
		else:unfinished.append(row)
	merged.append_array(waiting)
	merged.append_array(unfinished)
	merged.append_array(finished)
	merged.append_array(done)
	return merged

## Resident text rows (quest_service.text_page, every page): the tab's
## selected chapter, acceptable first, then still waiting, then completed.
## text_rows() keeps text_page()'s status texts, gate and repeat cycle.
func _text_rows(world: Object, service: Object) -> Array[Dictionary]:
	var level: int=int(world.get("level"))
	var class_id: int=_class_id(world,service)
	var listed: Array[Dictionary]=[]
	var open: Dictionary={}
	for row: Dictionary in service.text_rows(level,_category,class_id):
		if not _listed(world,int(row.get("source_id",0)),bool(row.get("completed",false))):continue
		listed.append(row)
		if bool(row.get("can_accept",false)):open[_quest_chapter(int(row.get("source_id",0)))]=true
	var chapter: int=_current_chapter(world,service,open)
	var ready: Array[Dictionary]=[]
	var waiting: Array[Dictionary]=[]
	var done: Array[Dictionary]=[]
	for row: Dictionary in listed:
		if chapter>0 and _quest_chapter(int(row.get("source_id",0)))!=chapter:continue
		if bool(row.get("completed",false)):done.append(_text_row(row))
		elif bool(row.get("can_accept",false)):ready.append(_text_row(row))
		else:waiting.append(_text_row(row))
	var shown: Array[Dictionary]=[]
	shown.append_array(ready)
	shown.append_array(waiting)
	shown.append_array(done)
	return shown

## Whether the original list shows this quest now: a bHideUntilGetReward
## row once done, and a ServerLimitSetID only on a
## server its ServerLimit rows name (a set without rows: the crafting
## approximation, KR 1); a fishing 업적 until it is received. Unknown IDs stay listed.
func _listed(world: Object, quest_id: int, completed: bool) -> bool:
	var flags: PackedInt32Array=FLAGS.of(quest_id)
	if flags.is_empty():return true
	if (flags[2] & FLAGS.HIDE_UNTIL_REWARD)!=0 and not completed:return false
	if completed and quest_id in ANGLING.ACHIEVEMENT_IDS:return false
	return flags[3]==0 or _server_allows(world,flags[3])

func _server_allows(world: Object, set_id: int) -> bool:
	if _server_memo.has(set_id):return bool(_server_memo[set_id])
	var allowed: bool
	if SOURCE.related("ServerLimit","ServerLimitSetID",set_id).is_empty():
		allowed=CRAFT_APPROX.empty_server_set_allows(SERVER_PROFILE.profile(world))
	else:
		allowed=bool(SERVER_PROFILE.allows(world,set_id).get("ok",false))
	_server_memo[set_id]=allowed
	return allowed

static func _quest_chapter(quest_id: int) -> int:
	var flags: PackedInt32Array=FLAGS.of(quest_id)
	return flags[1] if not flags.is_empty() else 0

## The QuestLevel chapters of this tab's quests: [{id, min, max, label,
## locked}] in QuestLevel order. Empty on a tab without chapters.
func _chapters(world: Object, service: Object) -> Array[Dictionary]:
	var chapters: Array[Dictionary]=[]
	if not _chapter_buttons or _category not in CHAPTER_TABS or service==null or not service.get("quests") is Array:return chapters
	var present: Dictionary={}
	for quest: Dictionary in service.get("quests"):
		if quest.has("source_id") and str(quest.get("category",""))==_category:present[_quest_chapter(int(quest.source_id))]=true
	var level: int=int(world.get("level"))
	for at: int in range(0,FLAGS.CHAPTERS.size(),4):
		var id: int=FLAGS.CHAPTERS[at]
		if not present.has(id):continue
		var label: String=str(SOURCE.row("DescData_Korean",FLAGS.CHAPTERS[at+3]).get("Description","")).strip_edges()
		if label.is_empty():label="%d~%d LV" % [FLAGS.CHAPTERS[at+1],FLAGS.CHAPTERS[at+2]]
		chapters.append({"id":id,"min":FLAGS.CHAPTERS[at+1],"max":FLAGS.CHAPTERS[at+2],"label":label,"locked":level<FLAGS.CHAPTERS[at+1]})
	return chapters

## The selected chapter; first opened, the first chapter with a quest the
## player can accept now (where the story continues), else the chapter of the
## player's level band (the highest unlocked one when the band has none).
func _current_chapter(world: Object, service: Object, acceptable: Dictionary={}) -> int:
	_chapter_rows=_chapters(world,service)
	if _chapter_rows.is_empty():return 0
	for chapter: Dictionary in _chapter_rows:
		if int(chapter.id)==_chapter and not bool(chapter.locked):return _chapter
	for chapter: Dictionary in _chapter_rows:
		if acceptable.has(int(chapter.id)) and not bool(chapter.locked):
			_chapter=int(chapter.id)
			return _chapter
	var pick: int=int(_chapter_rows[0].id)
	var level: int=int(world.get("level"))
	for chapter: Dictionary in _chapter_rows:
		if not bool(chapter.locked):pick=int(chapter.id)
		if level>=int(chapter.min) and level<=int(chapter.max):break
	_chapter=pick
	return pick

static func _text_row(row: Dictionary) -> Dictionary:
	var accept: bool=bool(row.get("can_accept",false))
	return {"id":str(row.id),"source_id":int(row.get("source_id",0)),"title":str(row.get("title","")),"completed":bool(row.get("completed",false)),
		"available":accept,"progress":1 if accept else 0,"objective":{"count":1},"status_reason":str(row.get("status","")),"text_row":true}

## The selected text row with its full record's goals and rewards.
func _detail(row: Dictionary) -> Dictionary:
	if not bool(row.get("text_row",false)):return row
	var world: Object=_world.get_ref() if _world!=null else null
	var service: Variant=world.get("quest_service") if world!=null else null
	var full: Dictionary=service.full_quest(str(row.id)) if service!=null and service.has_method("full_quest") else {}
	var merged: Dictionary=row.duplicate()
	for key: String in ["goals","source_rewards","description"]:
		if full.has(key):merged[key]=full[key]
	if int(row.get("source_id",0)) in ORIM_GOALS.QUESTS and merged.get("goals") is Array:
		merged["goals"]=ORIM_GOALS.shown(world,merged.goals)
		for goal: Dictionary in merged.goals:goal["description"]=_wrapped(str(goal.description),int(_layout.goal))
	return merged

func _tab_bindings(scope: Array[int], bindings: Dictionary) -> void:
	for category: String in TABS:
		var pair: Array=TABS[category]
		var shown: bool=category!="mission" or _routine_page!=null
		for index: int in range(2):
			var offset: int=int(pair[index])
			if category=="mission":scope.append(offset)
			bindings[offset]={"role":"button","visible":shown and ((category==_category) if index==0 else (category!=_category)),"activate":Callable(self,"_select_category").bind(category)}
	for offset: int in TAB_LABELS:
		scope.append(int(TAB_LABELS[offset]))
		bindings[int(TAB_LABELS[offset])]={"role":"static_source_text"}
	scope.append_array(TAB_ART)
	for category: String in TAB_NEW:
		scope.append(int(TAB_NEW[category]))
		bindings[int(TAB_NEW[category])]={"visible":_has_receivable(category)}
	scope.append(CLAN_MOVE)
	scope.append_array(CLAN_MOVE_ART)
	bindings[CLAN_MOVE]={"role":"button","activate":Callable(self,"_open_clan")}
	bindings[CLAN_MOVE_ART[0]]={"role":"static_source_text"}

## Whether a tab has something to receive (its Sprite_New). The missions count
## once their tables were read; the mark never reads them itself.
func _has_receivable(category: String) -> bool:
	var world: Object=_world.get_ref() if _world!=null else null
	if world==null:return false
	if category=="mission":
		var routines: Variant=world.get("routines")
		if not routines is Object or not routines.has_method("tables_loaded") or not routines.tables_loaded():return false
		for ids: Array in routines.contract().get("by_type",{}).values():
			for id: int in ids:
				if routines.receivable(id):return true
		return false
	var service: Variant=world.get("quest_service")
	if not service is Object or service.get("source")==null or not service.get("quests") is Array:return false
	if not _tab_memo.has(category):_tab_memo[category]=_first_receivable(world,service,category)
	return bool(_tab_memo[category])

func _gate_context(world: Object, service: Object) -> Dictionary:
	var context: Dictionary=(service.source_context as Dictionary).duplicate()
	context["level"]=int(world.get("level"))
	context["max_level"]=int(world.get("level"))
	context["class_id"]=_class_id(world,service)
	return context

func _first_receivable(world: Object, service: Object, category: String) -> bool:
	var context: Dictionary=_gate_context(world,service)
	var now: int=int(Time.get_unix_time_from_system())
	for quest: Dictionary in ([] if bool(service.get("save_blocked")) else service.get("quests")):
		if not quest.has("source_id") or str(quest.get("category",""))!=category or service.done(str(quest.id),now):continue
		if service.source.gate(quest,context,service.claimed,now).is_empty() and not _empty(service,int(quest.source_id)) and _listed(world,int(quest.source_id),false):return true
	if category=="achievement":
		for row: Dictionary in GrowthRows.rows(world.get("growth96")):
			if _receivable(row):return true
	return false

static func _class_id(world: Object, service: Object) -> int:
	var source: Variant=service.get("source")
	var classes: Variant=source.get("class_ids") if source is Object else null
	return int(classes.get(str(world.get("job_class")),-1)) if classes is Dictionary else -1

func _open_clan() -> Dictionary:
	var hud: Object=_hud.get_ref() if _hud!=null else null
	if hud==null or not hud.has_method("open_clan523"):return {"ok":false}
	hud.call_deferred("open_clan523")
	return {"ok":true,"opened":"clan523"}

## The 미션 tab: Quest_All with ProjectNode 1000 (Quest_Tab_Mission) in place
## of the main page.
func _stage_mission(parent: Object) -> Dictionary:
	var world: Object=_world.get_ref() if _world!=null else null
	if world==null or world.get("routines")==null:return _fail("source_quest_window_routines_unavailable")
	var bindings: Dictionary={CLOSE:{"role":"button","activate":Callable(self,"_close_requested")},TITLE:{"role":"static_source_text"}}
	var scope: Array[int]=[]
	for offset: int in ROOT_SCOPE:
		if offset!=MAIN_PROJECT:scope.append(offset)
	_tab_bindings(scope,bindings)
	_consume_touch(ROOT,scope,bindings)
	var out: Dictionary={}
	var page: Dictionary=_routine_page.project_binding(world,out)
	scope.append(RoutinePage.PROJECT)
	bindings[RoutinePage.PROJECT]=page.binding
	var next:=Scene.new()
	var result: Dictionary=next.configure_nodes(_pack,ROOT,scope,bindings)
	if not result.get("ok",false):next.free();return result
	var filled: Dictionary=_routine_page.fill(next,out,page)
	if not filled.get("ok",false):next.free();return filled
	var previous: Node2D=_scene
	next.position=Vector2(600.0,-337.5)
	parent.add_child(next)
	next.z_index=150
	_scene=next
	_page=null
	_staged="mission"
	_rows_content=null
	_clear_row_window()
	if is_instance_valid(previous) and not previous.is_queued_for_deletion():
		previous.hide()
		previous.queue_free()
	return {"ok":true,"handled":true,"member":ROOT,"category":_category,"mission":filled}

func _stage() -> Dictionary:
	var parent: Object=_parent.get_ref() if _parent!=null else null
	if parent==null:return _fail("source_quest_window_host_unavailable")
	_rows_dirty=false
	if _category=="mission" and _routine_page!=null:return _stage_mission(parent)
	_layout=ACHIEVEMENT_PAGE if _category=="achievement" and _pack.manifest.get("scenes",{}).has(TAB_ACHIEVEMENT) else MAIN_PAGE
	var rows: Array[Dictionary]=_rows()
	var selected: Dictionary={}
	for quest: Dictionary in rows:
		if str(quest.id)==_selected_id:selected=quest
	if selected.is_empty() and not rows.is_empty():
		selected=rows[0]
		_selected_id=str(selected.id)
	selected=_detail(selected)
	var bindings: Dictionary={CLOSE:{"role":"button","activate":Callable(self,"_close_requested")},TITLE:{"role":"static_source_text"}}
	var scope: Array[int]=ROOT_SCOPE.duplicate()
	var project: int=int(_layout.project)
	scope.erase(MAIN_PROJECT)
	scope.append(project)
	_tab_bindings(scope,bindings)
	var page: Dictionary=_page_bindings(selected,rows.is_empty())
	if not page.get("ok",false):return page
	_consume_touch(ROOT,scope,bindings)
	_consume_touch(str(_layout.member),page.scope,page.bindings)
	bindings[project]={"role":"project","visible":true,"source_node_offsets":page.scope,"bindings":page.bindings}
	var next:=Scene.new()
	var result: Dictionary=next.configure_nodes(_pack,ROOT,scope,bindings)
	if not result.get("ok",false):next.free();return result
	var main: Dictionary=next.project_player([project])
	if not main.get("ok",false):next.free();return main
	var page_player: Node2D=main.player
	_fill_slots(page_player,page.rewards)
	_fill_goals(page_player)
	var list_node: Variant=page_player.get("source_nodes").get(int(_layout.list))
	var content: Variant=(list_node.get_meta("source_list_content") if list_node.has_meta("source_list_content") else null) if is_instance_valid(list_node) else null
	if not content is Node2D:next.free();return _fail("source_quest_window_list_content_missing")
	var scroll_min: float=minf(0.0,LIST_SIZE.y+float(_layout.gap)-_row_step()*float(rows.size()))
	var scroll: float=clampf(_scroll,scroll_min,0.0)
	var visible_rows: Vector2i=_visible_rows(rows.size(),scroll)
	var row_scenes: Dictionary={}
	var mounted: Dictionary=_mount_rows(content,rows,visible_rows,row_scenes)
	if not mounted.get("ok",false):next.free();return mounted
	var buttons: Dictionary=_mount_chapters(page_player)
	if not buttons.get("ok",false):next.free();return buttons
	var previous: Node2D=_scene
	# QuestScene places Quest_All_Layout at the design centre (600, 337.5).
	next.position=Vector2(600.0,-337.5)
	parent.add_child(next)
	next.z_index=150
	_scene=next
	_staged=_category
	_page=page_player
	_rows_content=content
	_quest_rows=rows
	_row_scenes=row_scenes
	_row_window=visible_rows
	_scroll_min=scroll_min
	_scroll=scroll
	content.position.y=_scroll
	if is_instance_valid(previous) and not previous.is_queued_for_deletion():
		previous.hide()
		previous.queue_free()
	return {"ok":true,"handled":true,"member":ROOT,"category":_category,"chapter":_chapter if not _chapter_rows.is_empty() else 0,"chapters":_chapter_rows.size(),"rows":rows.size(),"selected_id":_selected_id}

func _row_step() -> float:
	return ROW_HEIGHT+float(_layout.gap)

## Updates the mounted page for a new selection or changed quests without
## building it again. False when the page itself must change.
func _update_in_place() -> bool:
	if _staged!=_category or not is_open():return false
	if _category=="mission":
		if not _routine_page.update_in_place(_world.get_ref()):return false
		_rows_dirty=false
		_update_tab_marks()
		return true
	if not is_instance_valid(_page) or not is_instance_valid(_rows_content):return false
	var rows: Array[Dictionary]=_quest_rows
	if _rows_dirty:
		var chapters: Array[Dictionary]=_chapter_rows
		var chapter: int=_chapter
		rows=_rows()
		if rows.is_empty() or _quest_rows.is_empty() or _chapter!=chapter or _chapter_rows!=chapters:return false
	if rows.is_empty():return false
	var selected: Dictionary={}
	for quest: Dictionary in rows:
		if str(quest.id)==_selected_id:selected=quest
	if selected.is_empty():selected=rows[0]
	_selected_id=str(selected.id)
	selected=_detail(selected)
	var scroll_min: float=minf(0.0,LIST_SIZE.y+float(_layout.gap)-_row_step()*float(rows.size()))
	var scroll: float=clampf(_scroll,scroll_min,0.0)
	var window: Vector2i=_visible_rows(rows.size(),scroll)
	if not _replace_rows(rows,window):return false
	_quest_rows=rows
	_row_window=window
	_scroll_min=scroll_min
	_scroll=scroll
	_rows_content.position.y=scroll
	if not _page.set_bound_text(int(_layout.goal),_goal_text(selected)).get("ok",false):return false
	if not _page.set_bound_text(int(_layout.story),_story_text(selected)).get("ok",false):return false
	_fill_goals(_page)
	for list: String in ["goals","stories"]:_page.set_bound_list_position(int(_layout[list]),_list_rest(_page,int(_layout[list])))
	_fill_slots(_page,_reward_views(selected))
	if _rows_dirty:_update_tab_marks()
	_rows_dirty=false
	return true

func _update_tab_marks() -> void:
	for category: String in TAB_NEW:_scene.set_bound_visible(int(TAB_NEW[category]),_has_receivable(category))

## Shows `rows` in the mounted list: a row scene of the same quest in the same
## state keeps its nodes (moved when its place changed), the others are built.
func _replace_rows(rows: Array[Dictionary], window: Vector2i) -> bool:
	var previous: Dictionary={}
	for index: int in _row_scenes:previous[str(_quest_rows[index].id)]=[_row_scenes[index],_quest_rows[index]]
	var kept: Dictionary={}
	for index: int in range(window.x,window.y):
		var id: String=str(rows[index].id)
		if not previous.has(id) or previous[id][1]!=rows[index]:continue
		var scene: Node2D=previous[id][0]
		if bool(scene.get_meta("selected",false))!=(id==_selected_id):continue
		kept[index]=scene
		previous.erase(id)
	if not _mount_rows(_rows_content,rows,window,kept).get("ok",false):return false
	for index: int in kept:kept[index].position.y=_row_y(index)
	for entry: Array in previous.values():
		entry[0].hide()
		entry[0].queue_free()
	_row_scenes=kept
	return true

## Row scenes hang from their panel's middle; the content origin is the list's
## lower left.
func _row_y(index: int) -> float:
	return ROW_HEIGHT*0.5-LIST_SIZE.y+_row_step()*float(index)

## One Quest_List_Button per chapter in Nd_Button's ListView (at most the
## six QuestLevel bands, which fit its 460 height without scrolling).
func _mount_chapters(page_player: Node2D) -> Dictionary:
	if int(_layout.chapters)==0:return {"ok":true}
	var list_node: Variant=page_player.get("source_nodes").get(CHAPTER_LIST)
	var content: Variant=(list_node.get_meta("source_list_content") if list_node.has_meta("source_list_content") else null) if is_instance_valid(list_node) else null
	if not content is Node2D:return _fail("source_quest_window_chapter_list_missing")
	for index: int in _chapter_rows.size():
		var row: Dictionary=_chapter_row(_chapter_rows[index])
		if not row.get("ok",false):return row
		var scene: Node2D=row.scene
		scene.position=Vector2(-float(row.panel_x),CHAPTER_HEIGHT*0.5-float(row.panel_y)-LIST_SIZE.y+(CHAPTER_HEIGHT+CHAPTER_GAP)*float(index))
		content.add_child(scene)
	return {"ok":true}

func _chapter_row(chapter: Dictionary) -> Dictionary:
	var id: int=int(chapter.id)
	var selected: bool=id==_chapter
	var locked: bool=bool(chapter.locked)
	var activate: Callable=Callable(self,"_select_chapter").bind(id)
	var scope: Array[int]=[int(CHAPTER.panel),int(CHAPTER.normal),int(CHAPTER.normal_img),int(CHAPTER.normal_label),int(CHAPTER.pressed),int(CHAPTER.pressed_img),int(CHAPTER.pressed_label),int(CHAPTER.lock)]
	var bindings: Dictionary={int(CHAPTER.normal):{"role":"button","visible":not selected,"activate":activate},
		int(CHAPTER.pressed):{"role":"button","visible":selected,"activate":activate},
		int(CHAPTER.normal_label):{"role":"source_text","text":str(chapter.label)},int(CHAPTER.pressed_label):{"role":"source_text","text":str(chapter.label)},
		int(CHAPTER.lock):{"visible":locked}}
	var tree: Dictionary=_pack.scene(CHAPTER_ROW).get("nodeTree",{})
	_consume_tree_touch(tree,scope,bindings)
	var scene:=Scene.new()
	var result: Dictionary=scene.configure_nodes(_pack,CHAPTER_ROW,scope,bindings)
	if not result.get("ok",false):scene.free();return result
	var panel: Dictionary=Scene._node_at_offset(tree,int(CHAPTER.panel))
	var widget: Dictionary=panel.get("options",{}).get("widgetOptions",{})
	var anchor: Array=widget.get("anchorPoint",[0,0])
	var position: Array=widget.get("position",[0,0])
	var panel_x: float=float(position[0])-float(anchor[0])*float(widget.get("size",[0,0])[0])
	return {"ok":true,"scene":scene,"panel_x":panel_x,"panel_y":-float(position[1])}

## A chapter button: its quests replace the list. A locked chapter (below
## its QuestLevel MinLevel) does not open.
func _select_chapter(id: int) -> Dictionary:
	for chapter: Dictionary in _chapter_rows:
		if int(chapter.id)!=id:continue
		if bool(chapter.locked):return {"ok":false,"chapter":id,"locked":true}
		if id==_chapter:return {"ok":true,"chapter":id,"already_selected":true}
		_cancel_pending_refresh()
		_chapter=id
		_selected_id=""
		_scroll=0.0
		_stage()
		return {"ok":true,"chapter":id}
	return {"ok":false,"chapter":id}

func _clear_row_window() -> void:
	_quest_rows.clear()
	_row_scenes.clear()
	_row_window=Vector2i.ZERO

## Scroll is the unscaled displacement of the list. The extra row on each
## side covers the authored inset/alignment; the range end is exclusive.
func _visible_rows(count: int,scroll: float) -> Vector2i:
	var top: float=-scroll
	return Vector2i(maxi(0,floori(top/_row_step())-ROW_OVERSCAN),mini(count,ceili((top+LIST_SIZE.y)/_row_step())+ROW_OVERSCAN))

func _mount_rows(content: Node2D,rows: Array[Dictionary],window: Vector2i,mounted: Dictionary) -> Dictionary:
	var prepared: Dictionary={}
	for index: int in range(window.x,window.y):
		if mounted.has(index):continue
		var row: Dictionary=_row(rows[index],str(rows[index].id)==_selected_id)
		if not row.get("ok",false):
			for pending: Node2D in prepared.values():pending.free()
			return row
		var scene: Node2D=row.scene
		scene.position=Vector2(-float(row.panel_x),_row_y(index))
		scene.set_meta("selected",str(rows[index].id)==_selected_id)
		prepared[index]=scene
	# A failed row keeps the previous clip and hit targets live. Retire the
	# old rows only after all incoming rows have been verified and built.
	for index: int in mounted.keys():
		if index>=window.x and index<window.y:continue
		var previous: Node2D=mounted[index]
		mounted.erase(index)
		previous.hide()
		previous.queue_free()
	for index: int in prepared:
		var scene: Node2D=prepared[index]
		content.add_child(scene)
		mounted[index]=scene
		if scene.get_meta("selected"):_play_select(scene)
	return {"ok":true}

## The selected row's mark plays its original Fx_Select_Active once.
static func _play_select(scene: Node2D) -> void:
	if not scene.has_method("project_player"):return
	for member: String in ROWS:
		var mark: Dictionary=scene.project_player([int(ROWS[member].select)])
		if mark.get("ok",false) and scene.source_member==member:mark.player.play("Fx_Select_Active",false)

func _page_bindings(selected: Dictionary, empty: bool) -> Dictionary:
	var scope: Array[int]=[]
	scope.assign(_layout.scope)
	var notice_text: int=int(_layout.notice_text)
	var bindings: Dictionary={int(_layout.title):{"role":"static_source_text"},int(_layout.reward_title):{"role":"static_source_text"},int(_layout.list):{"role":"source_list","row_offsets":[],"input":Callable(self,"_list_input")},int(_layout.notice):{"visible":empty},notice_text:{"role":"static_source_text"}}
	# No quest at all: the reason the quest data was refused (#653).
	var problem: String=_problem()
	if empty and not problem.is_empty():bindings[notice_text]={"role":"source_text","text":problem}
	scope.append(notice_text)
	# The two detail ListViews hold their one authored text row each; a story
	# longer than its list scrolls.
	bindings[int(_layout.goals)]={"role":"source_list","row_offsets":[int(_layout.goal)],"input":_detail_input.bind("goals","goal")}
	bindings[int(_layout.stories)]={"role":"source_list","row_offsets":[int(_layout.story)],"input":_detail_input.bind("stories","story")}
	# Nd_Button: the chapter buttons (Quest_List_Button rows) of this tab.
	if int(_layout.chapters)>0:
		scope.append(CHAPTER_LIST)
		bindings[CHAPTER_LIST]={"role":"source_list","row_offsets":[],"input":Callable(self,"_ignore_input")}
	scope.append(int(_layout.goal))
	scope.append(int(_layout.story))
	bindings[int(_layout.goal)]={"role":"source_text","text":_goal_text(selected)}
	bindings[int(_layout.story)]={"role":"source_text","text":_story_text(selected),"cocos_wrap":true}
	# Reward slots (Quest_Slot_Set): filled by _fill_slots.
	var slot_scope: Array[int]=[]
	var slot_bindings: Dictionary={}
	for index: int in range(REWARD_SLOTS.size()):
		slot_scope.append(REWARD_SLOTS[index])
		var common_scope: Array[int]=[SLOT_BUTTON,SLOT_BACKGROUND,SLOT_ICON,SLOT_AMOUNT]
		slot_bindings[REWARD_SLOTS[index]]={"role":"project","source_node_offsets":common_scope,"bindings":{
			SLOT_BUTTON:{"role":"button","activate":Callable(self,"_slot_pressed").bind(index)},
			SLOT_ICON:{"role":"source_asset_slot","visible":false},SLOT_AMOUNT:{"role":"source_text","text":"","visible":false}}}
	bindings[int(_layout.slots)]={"role":"project","source_node_offsets":slot_scope,"bindings":slot_bindings}
	return {"ok":true,"scope":scope,"bindings":bindings,"rewards":_reward_views(selected)}

static func _goal_text(selected: Dictionary) -> String:
	var goals: PackedStringArray=[]
	for goal: Dictionary in selected.get("goals",[]):goals.append(str(goal.get("description",goal.get("type_name",""))))
	var text: String="\n".join(goals) if not goals.is_empty() else str(selected.get("title",""))
	if not selected.is_empty() and not bool(selected.get("text_row",false)):
		var count: int=int((selected.get("objective",{}) as Dictionary).get("count",1)) if selected.get("objective") is Dictionary else 1
		text+=" (%d/%d)"%[int(selected.get("progress",0)),count]
	return text

## QuestView's own story (ScenarioDescID; a quest without one shows its title),
## then why it cannot be received now or its repeat cycle.
func _story_text(selected: Dictionary) -> String:
	var story: String=str(selected.get("description","")).strip_edges()
	if story.is_empty():story=str(selected.get("title",""))
	# A text row's status carries the repeat cycle (완료 · 다음 초기화 ...).
	var status: String=str(selected.get("status_reason",""))
	if not bool(selected.get("text_row",false)) and bool(selected.get("completed",false)):status="완료"
	var text: String=(story+"\n"+("" if status==ACCEPTABLE else _named_prerequisite(status))).strip_edges()
	# Points are not an ItemClass: named in the text, too.
	var blessing_points: int=0
	for reward: Variant in selected.get("source_rewards",[]):
		if reward is Dictionary:blessing_points+=QuestSource.base_blessing_points(reward)
	if blessing_points>0:text+="\n수령 보상 · 아인하사드의 축복 +%d" % blessing_points
	var unpaid: String=_unpaid(selected)
	if not unpaid.is_empty():text+="\n"+unpaid
	return _wrapped(text.replace("\r",""),int(_layout.story))

## Whether one of the six gives nothing here: no mark calls the player to it.
func _empty(service: Object, id: int) -> bool:
	if id not in ORIM_GOALS.QUESTS:return false
	if not _empty_memo.has(id):_empty_memo[id]=not _unpaid({"source_id":id,"source_rewards":service.full_quest(ORIM_GOALS.quest_key(id)).get("source_rewards",[])}).is_empty()
	return _empty_memo[id]

## UIErrorTextData_Korean 1651.
const NOT_GIVEN="아이템을 획득할 수 없습니다."
## The original rewards of one of the six 오림의 흔적 achievements that the item
## rules withhold, or "": its slots stay empty and a claim cannot be repeated,
## so the detail says it before the claim and a message after it.
func _unpaid(selected: Dictionary) -> String:
	if int(selected.get("source_id",0)) not in ORIM_GOALS.QUESTS:return ""
	var names: PackedStringArray=[]
	for reward: Variant in selected.get("source_rewards",[]):
		if reward is Dictionary and reward.get("source_item") is Dictionary and RETIRED.item(reward.get("RewardClassID")):names.append("%s %s개" % [ItemIdentity.original_name(int(reward.RewardClassID)),Kit._number(int(reward.get("Amount",0)))])
	return "" if names.is_empty() else ", ".join(names)+"\n"+NOT_GIVEN

## Breaks a detail text at its node's width where the engine's own wrap rule finds
## no break in a long word (two stories; the text would be refused).
func _wrapped(text: String, node: int) -> String:
	if _pack==null:return text
	var options: Dictionary=Scene._node_at_offset(_pack.scene(str(_layout.member)).get("nodeTree",{}),node).get("options",{})
	var font: FontFile=_pack.font(options.get("fontResource",{}))
	if font==null:return text
	var wrapped: Dictionary=TextWrap.flow_lines(font,text,int(options.fontSize),float(options.widgetOptions.size[0]))
	return "\n".join(wrapped.lines) if wrapped.get("ok",false) else text

## text_page's status of a quest with its receive button.
const ACCEPTABLE="수락 가능"
## gate() names a missing prerequisite by its quest number ("선행 퀘스트 264
## 필요"); the window shows that quest's title.
const PREREQUISITE="선행 퀘스트 "
func _named_prerequisite(status: String) -> String:
	if not status.begins_with(PREREQUISITE):return status
	var number: String=status.trim_prefix(PREREQUISITE).get_slice(" ",0)
	var world: Object=_world.get_ref() if _world!=null else null
	var service: Variant=world.get("quest_service") if world!=null else null
	var title: String=str(service.index.get("m523:quest:"+number,{}).get("title","")) if service is Object and service.get("index") is Dictionary else ""
	return status if title.is_empty() else status.replace(PREREQUISITE+number,"선행 퀘스트 '%s'" % title)

## [{kind, item, amount}] of the selected quest's base rewards this class
## receives (reward_plan's CharacterClassID rule), in table order.
func _reward_views(selected: Dictionary) -> Array[Dictionary]:
	var views: Array[Dictionary]=[]
	var world: Object=_world.get_ref() if _world!=null else null
	var service: Variant=world.get("quest_service") if world!=null else null
	var class_id: int=_class_id(world,service) if service is Object else -1
	for reward: Variant in selected.get("source_rewards",[]):
		if not reward is Dictionary or int(reward.get("RewardEnhancementTypeID",1))!=1:continue
		var character: int=int(reward.get("CharacterClassID",0))
		if character!=0 and class_id>=0 and character!=class_id:continue
		var amount: int=int(reward.get("Amount",0))
		if REWARD_ASSETS.has(reward.get("type_name")):
			views.append({"kind":str(reward.type_name),"item":0,"amount":amount})
			continue
		if not reward.get("source_item") is Dictionary:continue
		var item: int=int(reward.source_item.get("ItemClassID",reward.source_item.get("ID",0)))
		if not RETIRED.item(reward.get("RewardClassID")) and not RETIRED.item(item):views.append({"kind":"Item","item":item,"amount":amount,"name":str(reward.source_item.get("Name",""))})
	return views

## The authored goal Text is one line high and draws the first goal; the others
## follow it as rows of the same Text.
func _fill_goals(page: Node2D) -> void:
	var first: Node2D=page.source_nodes[int(_layout.goal)].get_meta("source_text")
	for old: Node in first.get_children():
		first.remove_child(old)
		old.queue_free()
	for index: int in range(1,first.source_lines.size()):
		var row:=GoalRow.new()
		var options: Dictionary=first.original_options.duplicate()
		options.text=first.source_lines[index]
		if not row.configure(first.original_font,options,first.original_size).get("ok",false):row.free();return
		row.position.y=(first.original_size.y+GOAL_GAP)*float(index)
		first.add_child(row)

## Original pictures and amounts of `rewards` into the page's five slots.
func _fill_slots(page: Node2D, rewards: Array[Dictionary]) -> void:
	_shown_rewards=rewards
	for index: int in range(REWARD_SLOTS.size()):
		var slot: Dictionary=page.project_player([int(_layout.slots),REWARD_SLOTS[index]])
		if not slot.get("ok",false):continue
		var shown: bool=index<rewards.size() and _reward_picture(slot.player,rewards[index],REWARD_SLOTS[index])
		if not shown:slot.player.set_bound_visible(SLOT_ICON,false)
		if index<rewards.size():slot.player.set_bound_text(SLOT_AMOUNT,Kit._number(int(rewards[index].amount)))
		slot.player.set_bound_visible(SLOT_AMOUNT,index<rewards.size())

func _problem() -> String:
	var world: Object=_world.get_ref() if _world!=null else null
	var service: Variant=world.get("quest_service") if world!=null else null
	if service==null or not (service.get("quests") is Array) or not (service.quests as Array).is_empty():return ""
	return str(service.get("problem")) if service.get("problem")!=null else ""

## The original item information popup of a reward (source_reward_item_info).
func _reward_info(item_class_id: int) -> Dictionary:
	return RewardInfo.toggle(_hud.get_ref() if _hud!=null else null,item_class_id)

## A tap on a reward: an item opens its information popup, experience and
## blessing points are named.
func _slot_pressed(index: int) -> Dictionary:
	if index>=_shown_rewards.size():return {"ok":true,"handled":false}
	var reward: Dictionary=_shown_rewards[index]
	if int(reward.item)>0:return _reward_info(int(reward.item))
	var hud: Object=_hud.get_ref() if _hud!=null else null
	if hud!=null and hud.has_method("show_message"):hud.call("show_message","%s +%s" % ["경험치" if reward.kind=="Exp" else "아인하사드의 축복",Kit._number(int(reward.amount))])
	return {"ok":true,"named":true}

func _reward_picture(player: Node2D, reward: Dictionary, offset: int) -> bool:
	var hud: Node=_hud.get_ref() if _hud!=null else null
	if REWARD_ASSETS.has(reward.kind):return IconScenes.show_item(player,SLOT_ICON,IMAGES.resolve_asset(int(REWARD_ASSETS[reward.kind])),hud)
	var owner: Dictionary=_item_picture(hud,int(reward.item),offset)
	if owner.get("ok",false):return player.set_bound_source_visual_result(SLOT_ICON,owner).get("ok",false) and player.set_bound_visible(SLOT_ICON,true).get("ok",false)
	# An item without a catalog record (변신 카드 of a quest) still has its icon.
	return IconScenes.show_item(player,SLOT_ICON,Choices.describe_choice_icon(int(reward.item),str(reward.name)),hud)

func _item_picture(hud: Node, item_class_id: int, offset: int) -> Dictionary:
	var world: Object=_world.get_ref() if _world!=null else null
	if hud==null or world==null:return {"ok":false}
	var record: Dictionary=RewardInfo.record_of(world,item_class_id)
	if record.is_empty():return {"ok":false}
	var name: String=str(record.get("name",""))
	var context: Dictionary={"member":SLOT,"node_offset":SLOT_ICON,"slot_project_offset":offset,"reference":name}
	context["source_slot_contract"]=Scene.external_scene_slot_contract(_pack,SLOT,SLOT_ICON)
	return InventoryImages.resolve_owned(hud,{"name":name,"reference":name,"record":record},context)

func _row(quest: Dictionary, is_selected: bool) -> Dictionary:
	var member: String=ROW_COMPLETE if bool(quest.get("completed",false)) else (ROW_REWARD if _receivable(quest) else ROW_PROGRESS)
	var spec: Dictionary=ROWS[member]
	var id: String=str(quest.id)
	var scope: Array[int]=[int(spec.panel),int(spec.bg),int(spec.label),int(spec.icon),int(spec.normal),int(spec.pressed)]
	var bindings: Dictionary={int(spec.label):{"role":"source_text","text":str(quest.get("title",""))},int(spec.normal):{"role":"button","visible":not is_selected,"activate":Callable(self,"_select_quest").bind(id)},int(spec.pressed):{"role":"button","visible":is_selected,"activate":Callable(self,"_select_quest").bind(id)},int(spec.panel):{"input":Callable(self,"_list_input")}}
	if member==ROW_REWARD:
		scope.append(int(spec.receive))
		bindings[int(spec.receive)]={"role":"button","activate":Callable(self,"_receive").bind(id)}
	if is_selected:
		scope.append(int(spec.select))
		bindings[int(spec.select)]={"role":"project","visible":true,"source_node_offsets":SELECT_SCOPE,"bindings":{}}
	if spec.has("complete"):
		scope.append(int(spec.complete))
		bindings[int(spec.complete)]={"role":"static_source_text"}
	var tree: Dictionary=_pack.scene(member).get("nodeTree",{})
	_consume_tree_touch(tree,scope,bindings)
	var scene:=Scene.new()
	var result: Dictionary=scene.configure_nodes(_pack,member,scope,bindings)
	if not result.get("ok",false):scene.free();return result
	var panel: Dictionary=Scene._node_at_offset(tree,int(spec.panel))
	var widget: Dictionary=panel.get("options",{}).get("widgetOptions",{})
	# Left edge of the row panel relative to the row root (position minus
	# anchor share): Quest_List_Reward is anchored 0 at -225, the others 0.5 at 0.
	var anchor: Array=widget.get("anchorPoint",[0,0])
	var panel_x: float=float(widget.get("position",[0,0])[0])-float(anchor[0])*float(widget.get("size",[0,0])[0])
	return {"ok":true,"scene":scene,"panel_x":panel_x}

## Received with the original receive button once its goal count is met.
static func _receivable(quest: Dictionary) -> bool:
	if bool(quest.get("completed",false)) or not bool(quest.get("available",false)):return false
	var objective: Variant=quest.get("objective",{})
	var count: int=int(objective.get("count",1)) if objective is Dictionary else 1
	return int(quest.get("progress",0))>=count

func _select_quest(id: String) -> Dictionary:
	if id==_selected_id:return {"ok":true,"selected_id":id,"already_selected":true}
	_selected_id=id
	_request_refresh()
	return {"ok":true,"selected_id":id}

func _select_category(category: String) -> Dictionary:
	_cancel_pending_refresh()
	_category=category
	_chapter=0
	_selected_id=""
	_scroll=0.0
	_stage()
	return {"ok":true,"category":category}

func _receive(id: String) -> Dictionary:
	_selected_id=id
	_mark_changed()
	if GrowthRows.is_row(id):
		var world: Object=_world.get_ref() if _world!=null else null
		var result: Dictionary=GrowthRows.claim(world.get("growth96") if world!=null else null,id)
		var hud: Node=_hud.get_ref() if _hud!=null else null
		if hud!=null and hud.has_method("show_message"):hud.call("show_message","성장 보상을 받았습니다." if result.get("ok",false) else str(result.get("message","")))
		_request_refresh()
		return {"ok":bool(result.get("ok",false)),"growth96":true,"quest_id":id}
	if _claim.is_valid():_claim.call(id)
	_tell_unpaid(id)
	_request_refresh()
	return {"ok":true,"emitted":true,"quest_id":id}

func _tell_unpaid(id: String) -> void:
	var world: Object=_world.get_ref() if _world!=null else null
	var service: Variant=world.get("quest_service") if world!=null else null
	var hud: Object=_hud.get_ref() if _hud!=null else null
	if not service is Object or not service.get("claimed") is Dictionary or not service.claimed.has(id) or hud==null or not hud.has_method("show_message"):return
	for row: Dictionary in _quest_rows:
		if str(row.id)!=id:continue
		var unpaid: String=_unpaid(_detail(row))
		if not unpaid.is_empty():hud.call("show_message",unpaid.replace("\n"," · "))
		return

func _request_refresh() -> void:
	# Input bursts and the world's deferred claim refresh need only one full
	# scene replacement before drawing. Claims themselves still run at once.
	if not is_open() or not _scene.is_inside_tree() or _refresh_pending:return
	_refresh_pending=true
	# A deferred HUD refresh may be queued after this selection callback.
	# Wait until the next process frame so both queue orders share one rebuild.
	var tree: SceneTree=_scene.get_tree()
	_refresh_tree=weakref(tree)
	_refresh_callback=Callable(self,"_flush_refresh").bind(_refresh_generation)
	tree.process_frame.connect(_refresh_callback,CONNECT_ONE_SHOT)

func _flush_refresh(generation: int) -> void:
	if generation!=_refresh_generation:return
	_refresh_pending=false
	_refresh_tree=null
	_refresh_callback=Callable()
	if is_open() and not _update_in_place():_stage()

func _cancel_pending_refresh() -> void:
	var tree: SceneTree=_refresh_tree.get_ref() as SceneTree if _refresh_tree!=null else null
	if tree!=null and _refresh_callback.is_valid() and tree.process_frame.is_connected(_refresh_callback):tree.process_frame.disconnect(_refresh_callback)
	_refresh_tree=null
	_refresh_callback=Callable()
	_refresh_generation+=1
	_refresh_pending=false

func _close_requested() -> Dictionary:
	var back: Callable=_go_back
	close()
	closed.emit()
	if back.is_valid():back.call()
	return {"ok":true,"closed":true}

func _ignore_input(_event: InputEvent) -> void:
	pass

## Drags the goals or the story while they are longer than their list.
func _detail_input(event: InputEvent, list: String, text: String) -> void:
	if not is_instance_valid(_page) or not (event is InputEventScreenDrag or (event is InputEventMouseMotion and event.button_mask&MOUSE_BUTTON_MASK_LEFT)):return
	var node: Node2D=_page.source_nodes.get(int(_layout[list]))
	var label: Node2D=_page.source_nodes.get(int(_layout[text])).get_meta("source_text")
	var content: Node2D=node.get_meta("source_list_content")
	var over: float=maxf(0.0,float(label.source_lines.size())*(label.source_line_height() if text=="story" else label.original_size.y+GOAL_GAP)-float(node.get_meta("source_size")[1]))
	var rest: float=-_list_rest(_page,int(_layout[list])).y
	var scale_y: float=absf(content.get_global_transform_with_canvas().get_scale().y)
	content.position.y=clampf(content.position.y+event.relative.y/(scale_y if scale_y>0.0 else 1.0),rest-over,rest)

## The list position that shows the first line.
static func _list_rest(page: Node2D, offset: int) -> Vector2:
	var node: Node2D=page.source_nodes.get(offset)
	var layout: Dictionary=node.get_meta("source_list_layout",{}) if is_instance_valid(node) else {}
	var rest: Vector2=layout.get("inner_position",Vector2.ZERO)
	return Vector2(rest.x,-rest.y)

func _list_input(event: InputEvent) -> void:
	if not is_instance_valid(_rows_content):return
	if event is InputEventScreenTouch or (event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT):
		_drag=event.pressed
		return
	var delta: float=0.0
	if event is InputEventScreenDrag:delta=event.relative.y
	elif event is InputEventMouseMotion and _drag:delta=event.relative.y
	elif event is InputEventMouseButton and event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
		delta=ROW_HEIGHT*(1.0 if event.button_index==MOUSE_BUTTON_WHEEL_UP else -1.0)
	if delta==0.0:return
	var scale_y: float=absf(_rows_content.get_global_transform_with_canvas().get_scale().y)
	if scale_y>0.0 and not event is InputEventMouseButton:delta/=scale_y
	_scroll_to(_scroll+delta)

func _scroll_to(requested: float) -> Dictionary:
	var scroll: float=clampf(requested,_scroll_min,0.0)
	var window: Vector2i=_visible_rows(_quest_rows.size(),scroll)
	if window!=_row_window:
		var mounted: Dictionary=_mount_rows(_rows_content,_quest_rows,window,_row_scenes)
		if not mounted.get("ok",false):return mounted
		_row_window=window
	_scroll=scroll
	_rows_content.position.y=scroll
	return {"ok":true}

## Touch-enabled original nodes inside the mounted subtrees that this window
## gives no action swallow their touch (as the client's modal window does).
func _consume_touch(member: String, scope: Array[int], bindings: Dictionary) -> void:
	_consume_tree_touch(_pack.scene(member).get("nodeTree",{}),scope,bindings)

static func _consume_tree_touch(tree: Dictionary, scope: Array[int], bindings: Dictionary) -> void:
	for offset: int in scope:
		_consume_subtree(Scene._node_at_offset(tree,offset),bindings)

static func _consume_subtree(node: Dictionary, bindings: Dictionary) -> void:
	if node.is_empty():return
	var options: Dictionary=node.get("options",{})
	var widget: Dictionary=options.get("widgetOptions",options.get("nodeOptions",options))
	var offset: int=int(node.get("_offset",-1))
	if bool(widget.get("touchEnabled",false)) and node.get("classname")!="ProjectNode":
		var binding: Dictionary=bindings.get(offset,{})
		if not binding.has("role") and not binding.has("input"):
			binding["role"]="consume"
			bindings[offset]=binding
	if node.get("classname")=="ProjectNode":return
	for child: Dictionary in node.get("children",[]):_consume_subtree(child,bindings)

static func _fail(code: String) -> Dictionary:
	return {"ok":false,"handled":false,"code":code}
