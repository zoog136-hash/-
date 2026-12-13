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
const Scene=preload("res://scripts/ui/original_ui/sprite_scene.gd")
const InventoryImages=preload("res://scripts/ui/original_ui/source_main_inventory_images.gd")
const RoutinePage=preload("res://scripts/ui/original_ui/source_main_routine_page.gd")
## 업적 tab: the level growth rewards (former 96레벨 보상 screen, world.growth96).
const GrowthRows=preload("res://scripts/progression/growth96_achievements.gd")
const QuestSource=preload("res://scripts/quests/source_quest523.gd")
const FLAGS=preload("res://scripts/quests/quest_view_flags523.gd")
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
const CHAPTER_HEIGHT: float=66.0
## Tabs whose quests carry QuestLevel chapters (TypeID 1 메인, 3 일반).
const CHAPTER_TABS: Array[String]=["main","common"]
const RETIRED=preload("res://scripts/loot/retired_runtime_items523.gd")
const RewardInfo=preload("res://scripts/ui/original_ui/source_reward_item_info.gd")
const MAIN_PROJECT=1728
const CLOSE=2412
const TITLE=3176
const ROOT_SCOPE: Array[int]=[32064,31608,28632,26500,25048,22696,21288,18928,17520,2412,3176,2092,MAIN_PROJECT]
## Tab buttons: [on, off] per TWILIGHT quest category; "mission" is the 523
## routine tab (Btn_Mission_On/Off, ProjectNode 1000, world.routines).
const TABS={"main":[26500,25048],"common":[22696,21288],"achievement":[18928,17520],"mission":[15168,13764]}
const TAB_LABELS={26500:26952,25048:25100,22696:23148,21288:21340,18928:19380,17520:17572,15168:15620,13764:13816}
## Quest_Tab_Main nodes.
const PAGE_SCOPE: Array[int]=[8084,7696,7308,6904,6444,5564,5124,4312,3984,3636,3380,2756,2332,1912,1284,172]
const GOAL_TEXT=5616
const STORY_TEXT=4364
const DETAIL_TITLE=6444
const REWARD_TITLE=3636
const LIST=1912
const NOTICE=172
const NOTICE_TEXT=224
const REWARD_SLOTS: Array[int]=[1200,900,660,420,136]
const SLOT_ICON=15012
const SLOT_BUTTON=15728
const SLOT_BACKGROUND=15316
const SLOT_AMOUNT=6880
## Row nodes per original row member: panel, label, normal/pressed buttons,
## receive button, new mark.
const ROWS={
	ROW_REWARD:{"panel":196,"label":6024,"icon":5584,"bg":6496,"normal":4872,"pressed":3924,"receive":616,"new":276},
	ROW_PROGRESS:{"panel":192,"label":5728,"icon":5292,"bg":6200,"normal":4580,"pressed":3584,"receive":268,"new":-1},
	ROW_COMPLETE:{"panel":160,"label":3932,"icon":3492,"bg":4404,"normal":2780,"pressed":1784,"receive":628,"new":236,"complete":1380},
}
const ROW_HEIGHT: float=80.0
const LIST_SIZE:=Vector2(450,460)
## The list content origin sits this far below the ListView's top edge.
const LIST_TOP_INSET: float=50.0
## text_page() page size (its own maximum); the window reads every page.
const MAX_ROWS: int=60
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
## The 미션 tab page, or null when its original members are not in the pack.
var _routine_page: RefCounted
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

func is_open() -> bool:
	return is_instance_valid(_scene) and not _scene.is_queued_for_deletion()

func open(parent: Node, world: Node, claim: Callable) -> Dictionary:
	if not is_instance_valid(parent) or not is_instance_valid(world):return _fail("source_quest_window_host_unavailable")
	_cancel_pending_refresh()
	_parent=weakref(parent)
	_world=weakref(world)
	_claim=claim
	return _stage()

func refresh() -> Dictionary:
	if not is_open():return {"ok":true,"handled":false}
	if _refresh_pending:return {"ok":true,"handled":true,"member":ROOT,"category":_category,"rows":_quest_rows.size(),"selected_id":_selected_id}
	return _stage()

func close() -> void:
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
## text_page() keeps its status texts, gate and repeat cycle.
func _text_rows(world: Object, service: Object) -> Array[Dictionary]:
	var level: int=int(world.get("level"))
	var source: Variant=service.get("source")
	var classes: Variant=source.get("class_ids") if source is Object else null
	var class_id: int=int(classes.get(str(world.get("job_class")),-1)) if classes is Dictionary else -1
	var listed: Array[Dictionary]=[]
	var open: Dictionary={}
	var first: Dictionary=service.text_page(level,_category,0,MAX_ROWS,"","all",-1,class_id)
	for page: int in range(int(first.get("pages",1))):
		var rows: Array=first.get("rows",[]) if page==0 else service.text_page(level,_category,page,MAX_ROWS,"","all",-1,class_id).get("rows",[])
		for row: Dictionary in rows:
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
## approximation, KR 1). Unknown IDs stay listed.
func _listed(world: Object, quest_id: int, completed: bool) -> bool:
	var flags: PackedInt32Array=FLAGS.of(quest_id)
	if flags.is_empty():return true
	if (flags[2] & FLAGS.HIDE_UNTIL_REWARD)!=0 and not completed:return false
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
	for key: String in ["goals","source_rewards"]:
		if full.has(key):merged[key]=full[key]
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
	_rows_content=null
	_clear_row_window()
	if is_instance_valid(previous) and not previous.is_queued_for_deletion():
		previous.hide()
		previous.queue_free()
	return {"ok":true,"handled":true,"member":ROOT,"category":_category,"mission":filled}

func _stage() -> Dictionary:
	var parent: Object=_parent.get_ref() if _parent!=null else null
	if parent==null:return _fail("source_quest_window_host_unavailable")
	if _category=="mission" and _routine_page!=null:return _stage_mission(parent)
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
	_tab_bindings(scope,bindings)
	var page: Dictionary=_page_bindings(selected,rows.is_empty())
	if not page.get("ok",false):return page
	_consume_touch(ROOT,scope,bindings)
	_consume_touch(TAB_MAIN,page.scope,page.bindings)
	bindings[MAIN_PROJECT]={"role":"project","visible":true,"source_node_offsets":page.scope,"bindings":page.bindings}
	var next:=Scene.new()
	var result: Dictionary=next.configure_nodes(_pack,ROOT,scope,bindings)
	if not result.get("ok",false):next.free();return result
	var main: Dictionary=next.project_player([MAIN_PROJECT])
	if not main.get("ok",false):next.free();return main
	var page_player: Node2D=main.player
	# Reward slots: the selected quest's original reward items.
	for index: int in range(page.reward_owners.size()):
		var owner: Dictionary=page.reward_owners[index]
		var slot: Dictionary=page_player.project_player([3380,REWARD_SLOTS[index]])
		if not slot.get("ok",false):continue
		var uploaded: Dictionary=slot.player.set_bound_source_visual_result(SLOT_ICON,owner)
		if uploaded.get("ok",false):slot.player.set_bound_visible(SLOT_ICON,true)
	var list_node: Variant=page_player.get("source_nodes").get(LIST)
	var content: Variant=(list_node.get_meta("source_list_content") if list_node.has_meta("source_list_content") else null) if is_instance_valid(list_node) else null
	if not content is Node2D:next.free();return _fail("source_quest_window_list_content_missing")
	var scroll_min: float=minf(0.0,LIST_SIZE.y-ROW_HEIGHT*float(rows.size()))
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

## One Quest_List_Button per chapter in Nd_Button's ListView (at most the
## six QuestLevel bands, which fit its 460 height without scrolling).
func _mount_chapters(page_player: Node2D) -> Dictionary:
	var list_node: Variant=page_player.get("source_nodes").get(CHAPTER_LIST)
	var content: Variant=(list_node.get_meta("source_list_content") if list_node.has_meta("source_list_content") else null) if is_instance_valid(list_node) else null
	if not content is Node2D:return _fail("source_quest_window_chapter_list_missing")
	for index: int in _chapter_rows.size():
		var row: Dictionary=_chapter_row(_chapter_rows[index])
		if not row.get("ok",false):return row
		var scene: Node2D=row.scene
		scene.position=Vector2(-float(row.panel_x),-LIST_SIZE.y-LIST_TOP_INSET+CHAPTER_HEIGHT*float(index+1))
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
	var panel_x: float=float(widget.get("position",[0,0])[0])-float(anchor[0])*float(widget.get("size",[0,0])[0])
	return {"ok":true,"scene":scene,"panel_x":panel_x}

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
static func _visible_rows(count: int,scroll: float) -> Vector2i:
	var top: float=-scroll
	return Vector2i(maxi(0,floori(top/ROW_HEIGHT)-ROW_OVERSCAN),mini(count,ceili((top+LIST_SIZE.y)/ROW_HEIGHT)+ROW_OVERSCAN))

func _mount_rows(content: Node2D,rows: Array[Dictionary],window: Vector2i,mounted: Dictionary) -> Dictionary:
	var prepared: Dictionary={}
	for index: int in range(window.x,window.y):
		if mounted.has(index):continue
		var row: Dictionary=_row(rows[index],str(rows[index].id)==_selected_id)
		if not row.get("ok",false):
			for pending: Node2D in prepared.values():pending.free()
			return row
		var scene: Node2D=row.scene
		scene.position=Vector2(-float(row.panel_x),-LIST_SIZE.y-LIST_TOP_INSET+ROW_HEIGHT*float(index+1))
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
	return {"ok":true}

func _page_bindings(selected: Dictionary, empty: bool) -> Dictionary:
	var scope: Array[int]=PAGE_SCOPE.duplicate()
	var bindings: Dictionary={DETAIL_TITLE:{"role":"static_source_text"},REWARD_TITLE:{"role":"static_source_text"},LIST:{"role":"source_list","row_offsets":[],"input":Callable(self,"_list_input")},NOTICE:{"visible":empty},NOTICE_TEXT:{"role":"static_source_text"}}
	# No quest at all: the reason the quest data was refused (#653).
	var problem: String=_problem()
	if empty and not problem.is_empty():bindings[NOTICE_TEXT]={"role":"source_text","text":problem}
	# The two detail ListViews hold their one authored text row each.
	bindings[5564]={"role":"source_list","row_offsets":[GOAL_TEXT],"input":Callable(self,"_ignore_input")}
	bindings[4312]={"role":"source_list","row_offsets":[STORY_TEXT],"input":Callable(self,"_ignore_input")}
	scope.append(NOTICE_TEXT)
	# Nd_Button: the chapter buttons (Quest_List_Button rows) of this tab.
	scope.append(CHAPTER_LIST)
	bindings[CHAPTER_LIST]={"role":"source_list","row_offsets":[],"input":Callable(self,"_ignore_input")}
	scope.append(GOAL_TEXT)
	scope.append(STORY_TEXT)
	var goals: PackedStringArray=[]
	for goal: Dictionary in selected.get("goals",[]):goals.append(str(goal.get("description",goal.get("type_name",""))))
	var count: int=int((selected.get("objective",{}) as Dictionary).get("count",1)) if selected.get("objective") is Dictionary else 1
	var goal_text: String="\n".join(goals) if not goals.is_empty() else str(selected.get("title",""))
	var text_row: bool=bool(selected.get("text_row",false))
	if not selected.is_empty() and not text_row:goal_text+=" (%d/%d)"%[int(selected.get("progress",0)),count]
	bindings[GOAL_TEXT]={"role":"source_text","text":goal_text}
	# A text row's status carries the repeat cycle (완료 · 다음 초기화 ...).
	var status: String=str(selected.get("status_reason","")) if text_row else ("완료" if bool(selected.get("completed",false)) else str(selected.get("status_reason","")))
	bindings[STORY_TEXT]={"role":"source_text","text":(str(selected.get("title",""))+"\n"+status).strip_edges()}
	# Reward slots (Quest_Slot_Set): original item pictures of the rewards.
	var slot_scope: Array[int]=[]
	var slot_bindings: Dictionary={}
	var owners: Array[Dictionary]=[]
	var rewards: Array=[]
	var blessing_points: int=0
	for reward: Variant in selected.get("source_rewards",[]):
		if not reward is Dictionary:continue
		if reward.get("type_name")=="Einasad":blessing_points+=preload("res://scripts/quests/source_quest523.gd").base_blessing_points(reward)
		if int(reward.get("RewardEnhancementTypeID",1))!=1 or not reward.get("source_item") is Dictionary:continue
		if not RETIRED.item(reward.get("RewardClassID")) and not RETIRED.item(reward.source_item.get("ItemClassID",reward.source_item.get("ID"))):
			rewards.append(reward)
	if blessing_points>0:
		# Points are not an ItemClass: use the existing detail text instead
		# of rendering a fake clickable item or manufacturing an icon.
		bindings[STORY_TEXT].text+="\n수령 보상 · 아인하사드의 축복 +%d" % blessing_points
	for index: int in range(REWARD_SLOTS.size()):
		var offset: int=REWARD_SLOTS[index]
		slot_scope.append(offset)
		var common_scope: Array[int]=[SLOT_BUTTON,SLOT_BACKGROUND]
		var common: Dictionary={SLOT_BUTTON:{"role":"button","displaystate":false,"activate":Callable()}}
		if index<rewards.size():
			# A tap on the reward opens its original item information popup.
			var reward_item: Dictionary=rewards[index].get("source_item",{})
			common[SLOT_BUTTON]={"role":"button","activate":Callable(self,"_reward_info").bind(int(reward_item.get("ItemClassID",reward_item.get("ID",0))))}
			var owner: Dictionary=_reward_picture(rewards[index],offset)
			if owner.get("ok",false):
				owners.append(owner)
				common_scope.append(SLOT_ICON)
				common[SLOT_ICON]={"role":"source_asset_slot","visible":false}
				common_scope.append(SLOT_AMOUNT)
				common[SLOT_AMOUNT]={"role":"source_text","text":str(int(rewards[index].get("Amount",0))),"visible":true}
		slot_bindings[offset]={"role":"project","source_node_offsets":common_scope,"bindings":common}
	bindings[3380]={"role":"project","source_node_offsets":slot_scope,"bindings":slot_bindings}
	return {"ok":true,"scope":scope,"bindings":bindings,"reward_owners":owners}

func _problem() -> String:
	var world: Object=_world.get_ref() if _world!=null else null
	var service: Variant=world.get("quest_service") if world!=null else null
	if service==null or not (service.get("quests") is Array) or not (service.quests as Array).is_empty():return ""
	return str(service.get("problem")) if service.get("problem")!=null else ""

## The original item information popup of a reward (source_reward_item_info).
func _reward_info(item_class_id: int) -> Dictionary:
	return RewardInfo.toggle(_hud.get_ref() if _hud!=null else null,item_class_id)

func _reward_picture(reward: Dictionary, offset: int) -> Dictionary:
	var hud: Node=_hud.get_ref() if _hud!=null else null
	var world: Object=_world.get_ref() if _world!=null else null
	if hud==null or world==null:return {"ok":false}
	var item: Dictionary=reward.get("source_item",{})
	var record: Dictionary=RewardInfo.record_of(world,int(item.get("ItemClassID",item.get("ID",0))))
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
	if GrowthRows.is_row(id):
		var world: Object=_world.get_ref() if _world!=null else null
		var result: Dictionary=GrowthRows.claim(world.get("growth96") if world!=null else null,id)
		var hud: Node=_hud.get_ref() if _hud!=null else null
		if hud!=null and hud.has_method("show_message"):hud.call("show_message","성장 보상을 받았습니다." if result.get("ok",false) else str(result.get("message","")))
		_request_refresh()
		return {"ok":bool(result.get("ok",false)),"growth96":true,"quest_id":id}
	if _claim.is_valid():_claim.call(id)
	_request_refresh()
	return {"ok":true,"emitted":true,"quest_id":id}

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
	if is_open():_stage()

func _cancel_pending_refresh() -> void:
	var tree: SceneTree=_refresh_tree.get_ref() as SceneTree if _refresh_tree!=null else null
	if tree!=null and _refresh_callback.is_valid() and tree.process_frame.is_connected(_refresh_callback):tree.process_frame.disconnect(_refresh_callback)
	_refresh_tree=null
	_refresh_callback=Callable()
	_refresh_generation+=1
	_refresh_pending=false

func _close_requested() -> Dictionary:
	close()
	closed.emit()
	return {"ok":true,"closed":true}

func _ignore_input(_event: InputEvent) -> void:
	pass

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
