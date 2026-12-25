extends RefCounted
## The original 523 콘텐츠 현황판 (할 일 목록): StatusBoard_All with its daily and
## weekly boards (StatusBoard_List_Contents rows), the 추천/직접 mode buttons
## and the contents setting view (StatusBoard_List_Type categories,
## StatusBoard_List_Contents_Setting entries, StatusBoard_List_Select
## registered slots, reset, 이벤트 컨텐츠 자동 등록). Entries, filters, limits
## and progress stay in world.routines (scripts/routine523); this file only
## mounts original nodes and routes their buttons.
## The category icons and boards are the ToDoListUICategory pictures of the
## installed image pack (without it their places stay empty). The window is
## mounted once: a press refills only the lists it changes.
## Not connected (reported): the time-charge bar and the shortcuts of rows
## whose window the offline game does not have (route_of).
const SourceRows=preload("res://scripts/resources/current523_definition_rows.gd")
const Router=preload("res://scripts/ui/original_ui/source_button_router.gd")
const RoutineTree=preload("res://scripts/ui/original_ui/source_main_routine_tree.gd")
const ROOT="UI/FloatingUi/StatusBoard_All.csb"
const ROW_CONTENTS="UI/FloatingUi/StatusBoard_List_Contents.csb"
const ROW_TYPE="UI/FloatingUi/StatusBoard_List_Type.csb"
const ROW_SETTING="UI/FloatingUi/StatusBoard_List_Contents_Setting.csb"
const ROW_SELECT="UI/FloatingUi/StatusBoard_List_Select.csb"
const SELECT_CLIP="Fx_Select"
const SELECT_END: float=155.0
const Metrics=preload("res://scripts/ui/original_ui/source_font_metrics.gd")
const Images=preload("res://scripts/ui/source523_image_assets.gd")
const RECIPE_PREFIX="patch523:"
## ToDoListTargetType: 2 rows are the account quests (QuestType Account) and
## the "계정 한정" recipes (ItemCraftView MainCategoryID 21), 22 rows the server
## ones (QuestType HiddenServer, 파견 / 탐험 / 수집); 12 is the character.
const BADGES: Dictionary={2:"Img_Account",22:"Img_Server"}
const DAILY_LIST="Nd_Contents_Info/Nd_Day/ListView"
const WEEKLY_LIST="Nd_Contents_Info/Nd_Weak/ListView"
const TYPE_LIST="Nd_Type/ListView"
const CATALOG_LIST="Nd_Contents_Setting/Nd_List/ListView"
const CHOSEN_LIST="Nd_List_Select/ListView"
const ESCAROS: int=314
const REQUIRED: Array[String]=[ROOT,ROW_CONTENTS,ROW_TYPE,ROW_SETTING,ROW_SELECT]
const B="Nd_StatusBoard/"
## Daily / weekly board nodes (Nd_Weak is the original node name).
const BOARDS={"daily":"Nd_Contents_Info/Nd_Day","weekly":"Nd_Contents_Info/Nd_Weak"}
## STATUSBOARD_ALL .. ND_TYPE\LISTVIEW (UIStaticTextData): the shown names of
## the ToDoList UI categories, whose table names are English.
const CATEGORY_LABELS={"Quest":"퀘스트","Craft":"제작","Etc":"기타","Dungeon":"던전","Clan":"혈맹"}
const RESET_LABELS={"daily":"일일","weekly":"주간"}
signal closed
var _pack: RefCounted
var _tree: RefCounted
var _world: WeakRef
var _parent: WeakRef
var _scene: Node2D
var _view: String="info"
var _reset: String="daily"
var _category: int=0
## ListView scroll state by list suffix: {content, min, value}.
var _scrolls: Dictionary={}
var _drag: bool=false
var last_result: Dictionary={}
## Mounted rows of the setting view: category / entry id -> {scene, out}.
var _type_rows: Dictionary={}
var _catalog_rows: Dictionary={}
## Node keys of the mounted window (tests and input probes).
var last_out: Dictionary={}

func configure(pack: RefCounted, hud: Node) -> Dictionary:
	for member: String in REQUIRED:
		if not pack.manifest.get("scenes",{}).has(member):return {"ok":false,"handled":false,"code":"source_status_board_member_missing","member":member}
	_pack=pack
	_tree=RoutineTree.new(pack,hud)
	return {"ok":true,"configured":true}

func is_open() -> bool:
	return is_instance_valid(_scene) and not _scene.is_queued_for_deletion()

func open(parent: Node, world: Node) -> Dictionary:
	if not is_instance_valid(parent) or not is_instance_valid(world) or world.get("routines")==null:return _fail("source_status_board_host_unavailable")
	_parent=weakref(parent)
	_world=weakref(world)
	_view="info"
	if is_open():close()
	return _stage()

func refresh() -> Dictionary:
	return _stage() if is_open() else {"ok":true,"handled":false}

func close() -> void:
	var previous: Node2D=_scene
	_scene=null
	_scrolls={}
	_type_rows={}
	_catalog_rows={}
	if is_instance_valid(previous) and not previous.is_queued_for_deletion():
		previous.hide()
		previous.queue_free()

func blocks_point(_point: Vector2) -> bool:
	return is_open()

func _runtime() -> Object:
	var world: Object=_world.get_ref() if _world!=null else null
	return world.get("routines") if world!=null else null

## The Clan category is online-only content (out of TWILIGHT's scope).
func _categories(runtime: Object) -> Array:
	var result: Array=[]
	for category: Dictionary in runtime.contract().get("todo",{}).get("categories",[]):
		if str(category.name)!="Clan":result.append(category)
	return result

func _offline(runtime: Object, entry: Dictionary) -> bool:
	return runtime.todo_offline(entry)

## The boards of one state: reset -> [{entry, status}].
func _board_rows(runtime: Object) -> Dictionary:
	var boards: Dictionary={}
	for reset: String in BOARDS:
		var rows: Array=[]
		if runtime.available():
			for row: Dictionary in runtime.todo_board(reset):
				if _offline(runtime,row.entry):rows.append(row)
		boards[reset]=rows
	return boards

func _frame_spec(runtime: Object, boards: Dictionary) -> Dictionary:
	var available: bool=runtime.available()
	var custom: bool=str(runtime.state.todo.mode)=="custom"
	var spec: Dictionary={}
	spec[B+"Nd_Contents_Info"]={"visible":_view=="info"}
	spec[B+"Nd_Contents_Setting"]={"visible":_view=="setting"}
	spec[B+"Btn_Close"]={"visible":_view=="info","activate":Callable(self,"_close_requested")}
	spec[B+"Btn_Back"]={"visible":_view=="setting","activate":Callable(self,"_back")}
	spec[B+"Nd_ModeChange"]={"visible":_view=="info"}
	spec[B+"Nd_ModeChange/Btn_Recommend"]={"visible":not custom,"activate":Callable(self,"_set_mode").bind("custom")}
	spec[B+"Nd_ModeChange/Btn_Custom"]={"visible":custom,"activate":Callable(self,"_set_mode").bind("recommend")}
	spec[B+"Nd_ModeChange/Fx_Click_Recommend"]={"visible":false}
	spec[B+"Nd_ModeChange/Fx_Click_Custom"]={"visible":false}
	for reset: String in BOARDS:
		var node: String=B+BOARDS[reset]
		spec[node+"/Nd_Title/Btn_Setting"]={"visible":custom and available,"activate":Callable(self,"_open_setting").bind(reset)}
		spec[node+"/Btn_Setting"]={"visible":custom and available,"activate":Callable(self,"_open_setting").bind(reset)}
		# The scenes still say 컨텐츠; the client's UIStaticTextData says 콘텐츠.
		spec[node+"/Nd_Title/Label"]={"role":"source_text","text":"%s 콘텐츠" % RESET_LABELS[reset]}
		spec[node+"/Label_Notice"]={"visible":(boards[reset] as Array).is_empty(),"role":"source_text",
			"text":"등록된 %s 콘텐츠가 없습니다." % RESET_LABELS[reset] if available else str(runtime.contract().get("problem",""))}
	_setting_spec(runtime,spec)
	for suffix: String in [DAILY_LIST,WEEKLY_LIST,CATALOG_LIST,CHOSEN_LIST,TYPE_LIST]:
		spec[suffix]={"input":Callable(self,"_list_input").bind(suffix)}
	return spec

func _stage() -> Dictionary:
	var parent: Object=_parent.get_ref() if _parent!=null else null
	var runtime: Object=_runtime()
	if parent==null or runtime==null:return _fail("source_status_board_host_unavailable")
	var boards: Dictionary=_board_rows(runtime)
	var spec: Dictionary=_frame_spec(runtime,boards)
	if is_open():_apply(_scene,last_out,spec)
	else:
		var out: Dictionary={}
		var built: Dictionary=_tree.scene_of(ROOT,spec,out)
		if not built.get("ok",false):
			last_result=built
			return built
		# StatusBoard_All is authored around the design centre (600, 337.5).
		built.scene.position=Vector2(600.0,-337.5)
		parent.add_child(built.scene)
		built.scene.z_index=150
		_scene=built.scene
		last_out=out
	# Only the shown view keeps rows.
	for suffix: String in ([TYPE_LIST,CATALOG_LIST,CHOSEN_LIST] if _view=="info" else [DAILY_LIST,WEEKLY_LIST]):_clear_list(suffix)
	var filled: Dictionary=_fill_info(_scene,last_out,boards) if _view=="info" else _fill_setting(_scene,last_out,runtime)
	if not filled.get("ok",false):
		close()
		last_result=filled
		return filled
	last_result={"ok":true,"handled":true,"member":ROOT,"view":_view,"mode":str(runtime.state.todo.mode),"filled":filled}
	return last_result

## Puts live values into mounted nodes (the keys the scene was bound with).
static func _apply(root: Node2D, out: Dictionary, spec: Dictionary) -> void:
	for pattern: String in spec:
		var values: Dictionary=spec[pattern]
		if not (values.has("visible") or values.has("text") or values.has("displaystate")):continue
		for key: String in out:
			if not key.ends_with("/"+pattern):continue
			var at: Dictionary=out[key]
			var player: Dictionary=root.project_player(at.chain)
			if player.get("ok",false):RoutineTree.apply(player.player,int(at.offset),values)

## Takes a list's rows out. The pressed button may be one of them, so they
## stay in the tree, hidden, until the frame ends.
func _clear_list(suffix: String) -> void:
	var content: Variant=_scrolls.get(suffix,{}).get("content")
	if is_instance_valid(content):
		for old: Node in (content as Node).get_children():
			(old as CanvasItem).hide()
			old.queue_free()
	if suffix==TYPE_LIST:_type_rows={}
	if suffix==CATALOG_LIST:_catalog_rows={}

## One ToDoListUICategory picture ("IconAssetId" or a "..BoardAssetId") at its
## authored place, read from the installed image pack; without it the place
## stays out, so the authored sample never shows.
static func picture_spec(category: int, field: String) -> Dictionary:
	var asset_id: int=int(SourceRows.row("ToDoListUICategory",category).get(field,0))
	if asset_id<=0:return {"exclude":true}
	var views: Array[Dictionary]=SourceRows.related("AssetView","AssetId",asset_id)
	if views.size()!=1:return {"exclude":true}
	var type_id: int=int(views[0].get("AssetTypeId",-1))
	var type: Dictionary=SourceRows.row("AssetType",type_id)
	var file: String=str(views[0].get("FilePath",""))
	if type.is_empty() or file.is_empty():return {"exclude":true}
	var path: String=str(type.get("Path","")).path_join(file)
	if not Images.resolve_asset_value(asset_id,type_id,path).get("ok",false):return {"exclude":true}
	return {"role":"source_asset","visible":true,"asset_ref":{"AssetView":views[0],"AssetType":type,"asset_id":asset_id,"declared_path":path}}

func _picture(category: int, field: String, reads: Dictionary) -> Dictionary:
	var key: String="board_picture|%d|%s" % [category,field]
	if not reads.has(key):reads[key]=picture_spec(category,field)
	return (reads[key] as Dictionary).duplicate()

## Common row parts: names from the original rows, the category's icon and
## board, the 계정 / 서버 badge.
func _entry_spec(spec: Dictionary, prefix: String, entry: Dictionary, board: String, reads: Dictionary) -> void:
	spec[prefix+"Label_Type"]={"role":"source_text","text":str(entry.sub_name)}
	spec[prefix+"Label_Name"]={"role":"source_text","text":str(entry.text)}
	spec[prefix+"Img_Sample"]=_picture(int(entry.category),board,reads)
	var badge: String=str(BADGES.get(int(entry.target_type),""))
	for name: String in ["Img_Account","Img_Server"]:spec[prefix+name]={"visible":true} if name==badge else {"exclude":true}
	var icon: Dictionary=_picture(int(entry.category),"IconAssetId",reads)
	spec["Nd_Icn/Sp_Icn"]=icon
	spec["Nd_Icn/Sp_Glow"]={"visible":true} if icon.has("role") else {"exclude":true}
	spec["Nd_Icn/Sp_Event"]={"visible":true} if bool(entry.is_event) else {"exclude":true}

## The badge is authored right of the sample name: it keeps that gap from the
## end of the live name.
func _place_badge(scene: Node2D, out: Dictionary, prefix: String, entry: Dictionary, member: String, reads: Dictionary) -> void:
	var badge: String=str(BADGES.get(int(entry.target_type),""))
	if badge.is_empty():return
	var name_at: Dictionary=RoutineTree.locate(scene,out,prefix+"Label_Name")
	var badge_at: Dictionary=RoutineTree.locate(scene,out,prefix+badge)
	if not name_at.get("ok",false) or not badge_at.get("ok",false):return
	var label: Node=name_at.player.source_nodes[name_at.offset]
	if not label.has_meta("source_text"):return
	var drawn: Node=label.get_meta("source_text")
	var raw: Dictionary=RoutineTree.Scene._node_at_offset(RoutineTree.StageReads.node_tree(_pack,member,reads),int(name_at.offset))
	var sample: float=float(raw.options.widgetOptions.size[0])
	badge_at.player.source_nodes[badge_at.offset].position.x+=Metrics.width(drawn.original_font,str(entry.text),int(drawn.original_options.fontSize))-sample

## IsShortcut or ShortcutType=0 alone does not identify a destination.
## Only the two named ToDoList rows also linked by the contract to the
## corresponding RoutineCompleteCount can navigate. No progress is granted.
static func mission_type(entry: Dictionary, status: Dictionary, anchors: Dictionary, original: Dictionary) -> int:
	if not status.get("known",false) or status.get("done",true):return 0
	var id: int=int(entry.get("id",0))
	var daily: bool=id==22
	if not daily and id!=32:return 0
	if int(original.get("ID",0))!=id or not original.get("IsShortcut",false):return 0
	if int(original.get("ShortcutType",-1))!=0 or int(original.get("ShortcutValue",-1))!=0:return 0
	if int(original.get("ToDoListType",0))!=(12 if daily else 22) or int(original.get("ToDoListResetType",0))!=(2 if daily else 12):return 0
	if int(original.get("ToDoListTargetType",0))!=12 or int(original.get("Value",-1))!=0 or original.get("IsEvent",true):return 0
	if entry.get("type_name","")!=("DailyMission" if daily else "WeeklyMission") or entry.get("reset","")!=("daily" if daily else "weekly"):return 0
	var link: Dictionary=entry.get("link",{})
	var target: int=4 if daily else 5
	if link.get("kind","")!="routine_complete" or int(link.get("routine_id",0))!=int(anchors.get(target,-1)):return 0
	return target

## Where a row's arrow leads besides the missions: [kind, argument], [] for
## none. A row states its content with ToDoListType, or with ShortcutType
## where that is not 0 (both number ToDoListType rows: 162 is a Quest whose
## ShortcutType 242 is BundlePayment); a craft row's Value is its ItemCraftID.
## `recipes` are the recipe ids the game has.
static func route_of(entry: Dictionary, status: Dictionary, original: Dictionary, recipes: Dictionary, shortcut_name: String) -> Array:
	if status.get("done",false) or int(original.get("ID",0))!=int(entry.get("id",-1)) or not original.get("IsShortcut",false):return []
	var value: int=int(original.get("Value",0))
	match shortcut_name:
		"BundlePayment":return ["shop",0]
		"Craft":return ["craft",value] if recipes.has(RECIPE_PREFIX+str(value)) else []
		"Expedition":
			if value==1:return ["card_dispatch",0]
			if value==2:return ["doll_explore",0]
		"SpecialDungeon":return ["dungeon","special"]
		"WorldDungeon":return ["escaros",0] if value==ESCAROS else ["dungeon","world"]
		"MasterDungeon":return ["dungeon","master"]
	return []

func _route(row: Dictionary) -> Array:
	var world: Object=_world.get_ref() if _world!=null else null
	if world==null or _mission_destination(row)!=0:return []
	var id: int=int(row.entry.id)
	var original: Dictionary=SourceRows.row("ToDoList",id)
	var shortcut: int=int(original.get("ShortcutType",0))
	var name: String=str(SourceRows.row("ToDoListType",shortcut).get("Name","")) if shortcut!=0 else str(row.entry.type_name)
	var crafting: Variant=world.get("crafting")
	return route_of(row.entry,row.status,original,crafting.recipes if crafting!=null else {},name)

func _move_to_content(reset: String, id: int, route: Array) -> Dictionary:
	var hud: Node=_tree.hud.get_ref()
	if hud!=null and is_open() and _view=="info" and _runtime()!=null:
		# A daily reset, a mode switch or a finished row can stale a button.
		for row: Dictionary in _runtime().todo_board(reset):
			if int(row.entry.id)!=id or _route(row)!=route:continue
			match str(route[0]):
				"shop":hud.open_shop()
				"craft":hud.open_crafting(RECIPE_PREFIX+str(route[1]))
				"card_dispatch":hud.open_card_dispatch()
				"doll_explore":hud.open_doll_explore()
				"escaros":hud.open_escaros523()
				"dungeon":hud.call("_open_source_dungeons",str(route[1]),0,"source_dungeons","던전")
			return {"ok":true,"route":route}
	return _fail("source_status_board_shortcut_unavailable")

func _mission_destination(row: Dictionary) -> int:
	var id: int=int(row.entry.id)
	if id not in [22,32]:return 0
	var target:=mission_type(row.entry,row.status,_runtime().contract().get("complete_by_type",{}),SourceRows.row("ToDoList",id))
	var hud: Node=_tree.hud.get_ref()
	var controller: Node=hud.get("original_main_ui_controller") if hud!=null else null
	if target==0 or controller==null or not controller.can_open_board_mission():return 0
	return target

func _move_to_mission(reset: String, id: int, target: int) -> Dictionary:
	# A daily reset, mode switch or newly finished mission can stale a button.
	if is_open() and _view=="info" and _runtime()!=null:
		for row: Dictionary in _runtime().todo_board(reset):
			if int(row.entry.id)==id and _mission_destination(row)==target:
				return _tree.hud.get_ref().original_main_ui_controller.open_board_mission(target)
	return _fail("source_status_board_mission_unavailable")

func _fill_info(root: Node2D, out: Dictionary, boards: Dictionary) -> Dictionary:
	var reads: Dictionary={}
	var placed: Dictionary={}
	for reset: String in BOARDS:
		var list: Dictionary=_tree.list_content(root,out,ROOT,BOARDS[reset]+"/ListView",reads)
		if not list.get("ok",false):return list
		var rows: Array=boards[reset]
		var done: int=0
		_clear_list(BOARDS[reset]+"/ListView")
		for index: int in range(rows.size()):
			var entry: Dictionary=rows[index].entry
			var status: Dictionary=rows[index].status
			var spec: Dictionary={}
			_entry_spec(spec,"Panel/",entry,"RecommandBoardAssetId",reads)
			var known: bool=bool(status.get("known",false))
			spec["Nd_Time/Nd_Timebar"]={"exclude":true}
			spec["Nd_Time/Label_Num"]={"role":"source_text","text":"%d / %d" % [int(status.current),int(status.total)] if known else "","visible":known}
			if not known:spec["Nd_Time/Label_Num"]={"exclude":true}
			var target:=_mission_destination(rows[index])
			spec["Panel/Btn_Move"]={"visible":true,"activate":Callable(self,"_move_to_mission").bind(reset,int(entry.id),target)} if target!=0 else {"exclude":true}
			var route: Array=_route(rows[index])
			if not route.is_empty():spec["Panel/Btn_Move"]={"visible":true,"activate":Callable(self,"_move_to_content").bind(reset,int(entry.id),route)}
			spec["Panel/Nd_Clear"]={"visible":true} if known and bool(status.done) else {"exclude":true}
			spec["Panel/Nd_Lock"]={"exclude":true}
			if known and bool(status.done):done+=1
			spec["Panel"]={"input":Callable(self,"_list_input").bind(BOARDS[reset]+"/ListView")}
			var row_out: Dictionary={}
			var built: Dictionary=_tree.scene_of(ROW_CONTENTS,spec,row_out,reads)
			if not built.get("ok",false):return built
			_place_badge(built.scene,row_out,"Panel/",entry,ROW_CONTENTS,reads)
			if target!=0 or not route.is_empty():
				var button: Node=built.scene.source_nodes[2916].get_meta("source_button")
				button.set_meta(Router.DRAG_META,spec["Panel"].input)
			_tree.add_row(list.content,ROW_CONTENTS,built.scene,index,list.size,2.0,reads)
		_scroll_setup(BOARDS[reset]+"/ListView",list,ROW_CONTENTS,rows.size(),2.0)
		placed[reset]={"rows":rows.size(),"done":done}
	return {"ok":true,"boards":placed}

func _setting_spec(runtime: Object, spec: Dictionary) -> void:
	var registered: Array=runtime.state.todo.custom.get(_reset,[])
	var s: String=B+"Nd_Contents_Setting/"
	spec[s+"Nd_List_Select/Nd_Title/Label"]={"role":"source_text","text":"등록된 %s 콘텐츠 (%d/%d)" % [RESET_LABELS[_reset],registered.size(),runtime.todo_limit()]}
	spec[s+"Nd_Title/Label"]={"role":"source_text","text":"콘텐츠 리스트"}
	spec[s+"Nd_Event_Check/Label"]={"role":"source_text","text":"이벤트 콘텐츠 자동 등록"}
	var can_reset: bool=not registered.is_empty()
	spec[s+"Nd_List_Select/Btn_Reset"]={"activate":Callable(self,"_reset_list"),"displaystate":can_reset}
	spec[s+"Nd_List_Select/Btn_Reset/Normal"]={"visible":can_reset}
	spec[s+"Nd_List_Select/Btn_Reset/Disabled"]={"visible":not can_reset}
	var auto: bool=bool(runtime.state.todo.event_auto)
	spec[s+"Nd_Event_Check/Nd_CheckBox/Btn_Off"]={"visible":not auto,"activate":Callable(self,"_set_event_auto").bind(true)}
	spec[s+"Nd_Event_Check/Nd_CheckBox/Btn_On"]={"visible":auto,"activate":Callable(self,"_set_event_auto").bind(false)}

func _fill_setting(root: Node2D, out: Dictionary, runtime: Object) -> Dictionary:
	var reads: Dictionary={}
	var categories: Array=_categories(runtime)
	var ids: Array=categories.map(func(c: Dictionary) -> int: return int(c.id))
	if _category not in ids and not ids.is_empty():_category=int(ids[0])
	var types: Dictionary=_tree.list_content(root,out,ROOT,TYPE_LIST,reads)
	if not types.get("ok",false):return types
	_clear_list(TYPE_LIST)
	for index: int in range(categories.size()):
		var category: Dictionary=categories[index]
		var id: int=int(category.id)
		var label: String=str(CATEGORY_LABELS.get(str(category.name),category.name))
		var icon: Dictionary=_picture(id,"IconAssetId",reads)
		var spec: Dictionary=_type_spec(id)
		for state: String in ["Btn_Normal","Btn_Pressed"]:
			spec["Panel_Type/"+state]["activate"]=Callable(self,"_select_category").bind(id)
			spec[state+"/Label"]={"role":"source_text","text":label}
			spec[state+"/Sp_Icon"]=icon.duplicate()
		var row_out: Dictionary={}
		var built: Dictionary=_tree.scene_of(ROW_TYPE,spec,row_out,reads)
		if not built.get("ok",false):return built
		_tree.add_row(types.content,ROW_TYPE,built.scene,index,types.size,2.0,reads)
		_type_rows[id]={"scene":built.scene,"out":row_out}
	_scroll_setup(TYPE_LIST,types,ROW_TYPE,categories.size(),2.0)
	var catalog: Dictionary=_fill_catalog(root,out,runtime,reads)
	if not catalog.get("ok",false):return catalog
	var chosen: Dictionary=_fill_chosen(root,out,runtime,reads)
	if not chosen.get("ok",false):return chosen
	return {"ok":true,"reset":_reset,"category":_category,"catalog":catalog.rows,"registered":chosen.registered}

func _type_spec(id: int) -> Dictionary:
	return {"Panel_Type/Btn_Normal":{"visible":id!=_category},"Panel_Type/Btn_Pressed":{"visible":id==_category}}

## The contents of the picked category.
func _fill_catalog(root: Node2D, out: Dictionary, runtime: Object, reads: Dictionary) -> Dictionary:
	var list: Dictionary=_tree.list_content(root,out,ROOT,CATALOG_LIST,reads)
	if not list.get("ok",false):return list
	_clear_list(CATALOG_LIST)
	var catalog: Array[Dictionary]=[]
	for row: Dictionary in runtime.todo_catalog(_reset,_category):
		if _offline(runtime,row.entry):catalog.append(row)
	for index: int in range(catalog.size()):
		var row: Dictionary=catalog[index]
		var spec: Dictionary={}
		_entry_spec(spec,"Panel/",row.entry,"SettingBoardAssetId",reads)
		spec["Panel/Nd_Select"]={"visible":true}
		spec["Nd_Select/Img_Select"]={"visible":bool(row.registered)}
		spec["Nd_Select/Fx_Glow"]={"exclude":true}
		spec["Nd_Select/Panel_Mask"]={"exclude":true}
		spec["Nd_Select/Btn_Select"]={"activate":Callable(self,"_toggle").bind(int(row.entry.id))}
		spec["Panel/Nd_Dimmed"]={"exclude":true}
		spec["Panel/Nd_Lock"]={"visible":true} if not bool(row.open) else {"exclude":true}
		spec["Nd_Lock/Label_Condition"]={"role":"source_text","text":"최소 레벨 : Lv %d" % int(row.lock_level)}
		spec["Panel"]={"input":Callable(self,"_list_input").bind(CATALOG_LIST)}
		var row_out: Dictionary={}
		var built: Dictionary=_tree.scene_of(ROW_SETTING,spec,row_out,reads)
		if not built.get("ok",false):return built
		_place_badge(built.scene,row_out,"Panel/",row.entry,ROW_SETTING,reads)
		_tree.add_row(list.content,ROW_SETTING,built.scene,index,list.size,2.0,reads)
		# Fx_Select fades the registered mark in; a listed row shows its end.
		if bool(row.registered):built.scene.seek_frame(SELECT_END)
		_catalog_rows[int(row.entry.id)]={"scene":built.scene,"out":row_out,"registered":bool(row.registered)}
	_scroll_setup(CATALOG_LIST,list,ROW_SETTING,catalog.size(),2.0)
	return {"ok":true,"rows":catalog.size()}

## The registered contents and the next free place.
func _fill_chosen(root: Node2D, out: Dictionary, runtime: Object, reads: Dictionary) -> Dictionary:
	var chosen: Dictionary=_tree.list_content(root,out,ROOT,CHOSEN_LIST,reads)
	if not chosen.get("ok",false):return chosen
	_clear_list(CHOSEN_LIST)
	var registered: Array=runtime.state.todo.custom.get(_reset,[])
	var entries: Dictionary=runtime.contract().get("todo",{}).get("entries",{})
	var slots: int=mini(runtime.todo_limit(),registered.size()+1)
	for index: int in range(slots):
		var spec: Dictionary={"Panel/Panel_Disabled":{"exclude":true},"Panel/Fx_Off_Loop":{"exclude":true},"Panel/Nd_Select":{"exclude":true}}
		var filled: bool=index<registered.size() and entries.has(int(registered[index]))
		spec["Panel/Panel_Empty"]={"visible":true} if not filled else {"exclude":true}
		spec["Panel/Panel_Normal"]={"visible":true} if filled else {"exclude":true}
		spec["Panel_Empty/Label"]={"role":"source_text","text":"원하는 콘텐츠를 추가해주세요."}
		spec["Panel_Empty/Label_Num"]={"role":"source_text","text":str(index+1)}
		spec["Panel_Normal/Label_Num"]={"role":"source_text","text":str(index+1)}
		spec["Panel_Empty/Img_Select"]={"exclude":true}
		if filled:
			_entry_spec(spec,"Panel_Normal/",entries[int(registered[index])],"CustomBoardAssetId",reads)
		spec["Panel"]={"input":Callable(self,"_list_input").bind(CHOSEN_LIST)}
		var row_out: Dictionary={}
		var built: Dictionary=_tree.scene_of(ROW_SELECT,spec,row_out,reads)
		if not built.get("ok",false):return built
		if filled:_place_badge(built.scene,row_out,"Panel_Normal/",entries[int(registered[index])],ROW_SELECT,reads)
		_tree.add_row(chosen.content,ROW_SELECT,built.scene,index,chosen.size,2.0,reads)
	_scroll_setup(CHOSEN_LIST,chosen,ROW_SELECT,slots,2.0)
	return {"ok":true,"registered":registered.size()}

## Scroll range of one filled list (rows top-down, content moves up).
func _scroll_setup(suffix: String, list: Dictionary, member: String, rows: int, gap: float) -> void:
	var panel: Array=(_pack.scene(member).get("nodeTree",{}).get("children",[]) as Array)
	var height: float=float(panel[0].get("options",{}).get("widgetOptions",{}).get("size",[0,0])[1]) if not panel.is_empty() else 0.0
	var minimum: float=minf(0.0,float(list.size.y)-(height+gap)*float(rows))
	var value: float=clampf(float(_scrolls.get(suffix,{}).get("value",0.0)),minimum,0.0)
	var before: Dictionary=_scrolls.get(suffix,{})
	var base: float=float(before.base) if before.get("content")==list.content else (list.content as Node2D).position.y
	_scrolls[suffix]={"content":list.content,"min":minimum,"value":value,"step":height+gap,"base":base}
	(list.content as Node2D).position.y=base+value

func _list_input(event: InputEvent, suffix: String) -> void:
	var entry: Dictionary=_scrolls.get(suffix,{})
	var content: Variant=entry.get("content")
	if not content is Node2D or not is_instance_valid(content):return
	if event is InputEventScreenTouch or (event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT):
		_drag=event.pressed
		return
	var delta: float=0.0
	if event is InputEventScreenDrag:delta=event.relative.y
	elif event is InputEventMouseMotion and _drag:delta=event.relative.y
	elif event is InputEventMouseButton and event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
		delta=float(entry.step)*(1.0 if event.button_index==MOUSE_BUTTON_WHEEL_UP else -1.0)
	if delta==0.0:return
	var scale_y: float=absf(content.get_global_transform_with_canvas().get_scale().y)
	if scale_y>0.0 and not event is InputEventMouseButton:delta/=scale_y
	entry.value=clampf(float(entry.value)+delta,float(entry.min),0.0)
	content.position.y=float(entry.base)+float(entry.value)

func _report(result: Dictionary) -> void:
	var hud: Object=_tree.hud.get_ref() if _tree.hud!=null else null
	if hud!=null and hud.has_method("show_message") and not result.get("ok",false):hud.show_message(str(result.get("error","")))

func _set_mode(mode: String) -> Dictionary:
	var result: Dictionary=_runtime().todo_set_mode(mode)
	_report(result)
	_stage()
	return result

func _open_setting(reset: String) -> Dictionary:
	_view="setting"
	_reset=reset
	_stage()
	return {"ok":true,"reset":reset}

func _back() -> Dictionary:
	_view="info"
	_stage()
	return {"ok":true}

func _select_category(category: int) -> Dictionary:
	var before: int=_category
	_category=category
	if not is_open() or _view!="setting" or not _type_rows.has(category):
		_stage()
		return {"ok":true,"category":category}
	for id: int in [before,category]:
		if _type_rows.has(id):_apply(_type_rows[id].scene,_type_rows[id].out,_type_spec(id))
	if before!=category:
		_scrolls[CATALOG_LIST]["value"]=0.0
		var filled: Dictionary=_fill_catalog(_scene,last_out,_runtime(),{})
		if not filled.get("ok",false):return filled
		last_result.filled["category"]=category
		last_result.filled["catalog"]=filled.rows
	return {"ok":true,"category":category}

## Registration changed: the marks, the registered list, its title and reset.
func _registration_changed() -> void:
	if not is_open() or _view!="setting":
		_stage()
		return
	var runtime: Object=_runtime()
	var registered: Array=runtime.state.todo.custom.get(_reset,[])
	for id: int in _catalog_rows:
		var held: Dictionary=_catalog_rows[id]
		if bool(held.registered)==(id in registered):continue
		held.registered=id in registered
		_apply(held.scene,held.out,{"Nd_Select/Img_Select":{"visible":held.registered}})
		if held.registered:held.scene.play(SELECT_CLIP,false)
	var spec: Dictionary={}
	_setting_spec(runtime,spec)
	_apply(_scene,last_out,spec)
	var filled: Dictionary=_fill_chosen(_scene,last_out,runtime,{})
	if filled.get("ok",false):last_result.filled["registered"]=filled.registered

func _toggle(id: int) -> Dictionary:
	var result: Dictionary=_runtime().todo_register(id)
	_report(result)
	if result.get("ok",false):_registration_changed()
	return result

func _reset_list() -> Dictionary:
	var result: Dictionary=_runtime().todo_reset(_reset)
	_registration_changed()
	return result

func _set_event_auto(on: bool) -> Dictionary:
	var result: Dictionary=_runtime().todo_set_event_auto(on)
	if is_open():
		var spec: Dictionary={}
		_setting_spec(_runtime(),spec)
		_apply(_scene,last_out,spec)
	return result

func _close_requested() -> Dictionary:
	close()
	closed.emit()
	return {"ok":true,"closed":true}

static func _fail(code: String) -> Dictionary:
	return {"ok":false,"handled":false,"code":code}
