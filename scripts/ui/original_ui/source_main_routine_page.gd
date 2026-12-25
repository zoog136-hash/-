extends RefCounted
## The original 523 quest window's 미션 tab (Quest_All ProjectNode 1000 =
## Quest_Tab_Mission): the mission type buttons (Quest_List_Button), the
## mission rows (Quest_List_Mission_Progress / _Reward / _Complete), the
## "미션 달성" bonus bar (Nd_Achieve) and 모두 받기. Every rule, count, reset and
## reward stays in world.routines (scripts/routine523); this file only mounts
## original nodes and routes their buttons.
## Not connected (reported): the row 바로 가기 button (the missions' RoutineView
## TeleportTerritoriesID is 0: no destination in the tables).
const RoutineTree=preload("res://scripts/ui/original_ui/source_main_routine_tree.gd")
const RewardInfo=preload("res://scripts/ui/original_ui/source_reward_item_info.gd")
const Kit=preload("res://scripts/ui/original_ui/source_main_window_kit.gd")
const Choices=preload("res://scripts/ui/patch523_reward_choice.gd")
const IconScenes=preload("res://scripts/ui/original_ui/source_native_icon_scenes.gd")
const IMAGES=preload("res://scripts/ui/source523_image_assets.gd")
const SRC=preload("res://scripts/routine523/routine523_source.gd")
## AssetView 3773 Item/BlessPoint.png: Icon 1859, the Einasad rewards' own
## (Reward.RewardClassID 1859 and the Currency "Einasad" row).
const BLESSING_ASSET: int=3773
const TAB_MISSION="UI/Quest/Quest_Tab_Mission.csb"
const ROW_PROGRESS="UI/Quest/Quest_List_Mission_Progress.csb"
const ROW_REWARD="UI/Quest/Quest_List_Mission_Reward.csb"
const ROW_COMPLETE="UI/Quest/Quest_List_Mission_Complete.csb"
const ROW_BUTTON="UI/Quest/Quest_List_Button.csb"
const REQUIRED: Array[String]=[TAB_MISSION,ROW_PROGRESS,ROW_REWARD,ROW_COMPLETE,ROW_BUTTON]
## Quest_All ProjectNode of Quest_Tab_Mission.
const PROJECT=1000
const P=""
const ROW_HEIGHT: float=80.0
var _tree: RefCounted
var _world: WeakRef
var _hud: WeakRef
var _refresh: Callable
var _type: int=4
var _content: Node2D
var _scroll: float=0.0
var _scroll_min: float=0.0
var _drag: bool=false
var last_result: Dictionary={}
## The mounted tab, its node keys, the type buttons {type: [scene, keys]} and
## the rows in order [{row, member, scene, out}] (update_in_place).
var _root: Node2D
var _out: Dictionary={}
var _buttons: Dictionary={}
var _row_scenes: Array=[]
var _list: Dictionary={}
## The MissionComplete view the 미션 달성 bar shows.
var _complete: Dictionary={}
## The last 모두 받기 result ({ok, claimed, kept, detail} or the claim's refusal).
var last_claim: Dictionary={}

func configure(pack: RefCounted, hud: Node, refresh: Callable) -> Dictionary:
	for member: String in REQUIRED:
		if not pack.manifest.get("scenes",{}).has(member):return {"ok":false,"code":"source_routine_page_member_missing","member":member}
	_tree=RoutineTree.new(pack,hud)
	_hud=weakref(hud)
	_refresh=refresh
	return {"ok":true}

func _runtime() -> Object:
	var world: Object=_world.get_ref() if _world!=null else null
	return world.get("routines") if world!=null else null

## {binding} of ProjectNode 1000 for Quest_All, filling `out` with node keys.
func project_binding(world: Node, out: Dictionary) -> Dictionary:
	_world=weakref(world)
	var runtime: Object=_runtime()
	var staged: Dictionary=_spec(runtime)
	var bound: Dictionary=_tree.bind(TAB_MISSION,"",[PROJECT],staged.spec,out)
	return {"ok":true,"binding":{"role":"project","visible":true,"source_node_offsets":bound.scope,"bindings":bound.bindings},"rows":staged.rows,"complete":staged.complete}

func _spec(runtime: Object) -> Dictionary:
	var spec: Dictionary={}
	var c: Dictionary=runtime.contract() if runtime!=null else {}
	var available: bool=runtime!=null and c.get("ok",false)
	var rows: Array[Dictionary]=runtime.missions_of(_type) if available else ([] as Array[Dictionary])
	var receivable: bool=false
	for row: Dictionary in rows:
		if row.status=="receivable":receivable=true
	# Nd_Achieve: the MissionComplete routine counting this type (none for
	# MissionWorldWeekly).
	var complete_id: int=int(c.get("complete_by_type",{}).get(_type,0)) if available else 0
	var complete: Dictionary=runtime.view(complete_id) if complete_id>0 else {}
	spec[P+"Nd_Achieve"]={"visible":not complete.is_empty()}
	if not complete.is_empty():
		var amount: int=maxi(1,int(complete.amount))
		spec[P+"Nd_Achieve/Label"]={"role":"source_text","text":"%s(%d/%d)" % [str(complete.title),int(complete.progress),int(complete.amount)]}
		spec[P+"Nd_Achieve/Gauge"]={"role":"source_percent","percent":100.0*float(complete.progress)/float(amount)}
		var can: bool=complete.status=="receivable"
		spec[P+"Nd_Achieve/Button"]={"activate":Callable(self,"_claim_complete"),"displaystate":can}
		spec[P+"Nd_Achieve/Button/Label_Normal"]={"visible":can}
		spec[P+"Nd_Achieve/Button/Label_Disabled"]={"visible":not can}
		_complete=complete
		_slot_spec(spec,P+"Nd_Achieve/Common_Slim_ItemSlot/",complete.rewards)
		spec[P+"Nd_Achieve/Common_Slim_ItemSlot/Btn"]={"activate":Callable(self,"_complete_reward_pressed")}
	spec[P+"Nd_List/ListView"]={"input":Callable(self,"_list_input")}
	spec[P+"Nd_Notice"]={"visible":rows.is_empty()}
	if rows.is_empty():
		spec[P+"Nd_Notice/Text_Info"]={"role":"source_text","text":str(c.get("problem","")) if not available and runtime!=null else "진행 중인 퀘스트가 없습니다."}
	spec[P+"Btn_All_Receive"]={"activate":Callable(self,"_claim_all"),"displaystate":receivable}
	spec[P+"Btn_All_Receive/Normal"]={"visible":receivable}
	spec[P+"Btn_All_Receive/Disabled"]={"visible":not receivable}
	last_result={"type":_type,"rows":rows.size(),"receivable":receivable,"complete_id":complete_id}
	return {"spec":spec,"rows":rows,"complete":complete}

## A press on the mounted tab (another type, a claim) changes the type
## buttons, the 미션 달성 bar, 모두 받기 and the mission rows that differ; the
## scene stays. False when the page has to be built again.
func update_in_place(world: Object) -> bool:
	var runtime: Object=_runtime()
	if world==null or runtime==null or not is_instance_valid(_root) or not is_instance_valid(_content) or _out.is_empty():return false
	var staged: Dictionary=_spec(runtime)
	# A type without its own 미션 달성 routine hides the bar: its bindings differ.
	for suffix: String in staged.spec:
		var located: Dictionary=RoutineTree.locate(_root,_out,suffix)
		if not located.get("ok",false):return false
		if not RoutineTree.apply(located.player,located.offset,staged.spec[suffix]):return false
	if not staged.complete.is_empty():_reward_picture(_root,_out,"Nd_Achieve/Common_Slim_ItemSlot/Sp_IconSample",staged.complete.rewards)
	var c: Dictionary=runtime.contract()
	for type_id: int in _buttons:
		var on: bool=type_id==_type
		var entry: Array=_buttons[type_id]
		for state: Array in [["Panel/Btn_Normal",not on],["Panel/Btn_Pressed",on],["Panel/Sprite_New",_type_waiting(runtime,c,type_id)]]:
			var located: Dictionary=RoutineTree.locate(entry[0],entry[1],state[0])
			if not located.get("ok",false) or not located.player.set_bound_visible(located.offset,state[1]).get("ok",false):return false
	return _fill_rows(staged.rows,{}).get("ok",false)

func _type_waiting(runtime: Object, c: Dictionary, type_id: int) -> bool:
	for id: int in c.by_type.get(type_id,[]):
		if runtime.receivable(id):return true
	for id: int in c.by_type.get(SRC.COMPLETE_TYPE,[]):
		if int(c.missions[id].get("counts_type",0))==type_id and runtime.receivable(id):return true
	return false

## The reward its slot shows: the item, else the blessing points.
static func _slot_reward(rewards: Array) -> Dictionary:
	for kind: String in ["item","blessing"]:
		for reward: Dictionary in rewards:
			if reward.kind==kind:return reward
	return {}

## Reward slot of Common_Slot: original picture and amount.
func _slot_spec(spec: Dictionary, prefix: String, rewards: Array) -> void:
	var shown: Dictionary=_slot_reward(rewards)
	spec[prefix+"Btn"]={"activate":Callable(self,"_reward_pressed").bind(shown)}
	spec[prefix+"Sp_IconSample"]={"role":"source_asset_slot","visible":false}
	spec[prefix+"Text_Amount"]={"role":"source_text","text":Kit._number(int(shown.get("amount",0))),"visible":not shown.is_empty()}

## Fills the type buttons, the mission rows and the reward pictures.
func fill(root: Node2D, out: Dictionary, staged: Dictionary) -> Dictionary:
	var runtime: Object=_runtime()
	var c: Dictionary=runtime.contract() if runtime!=null else {}
	var pictures: int=0
	var reads: Dictionary={}
	_root=root
	_out=out
	_buttons={}
	_row_scenes=[]
	if not staged.complete.is_empty() and _reward_picture(root,out,"Nd_Achieve/Common_Slim_ItemSlot/Sp_IconSample",staged.complete.rewards):pictures+=1
	# Mission type buttons.
	var buttons: Dictionary=_tree.list_content(root,out,TAB_MISSION,"Nd_Button/ListView",reads)
	if not buttons.get("ok",false):return buttons
	var types: Array[int]=SRC.TYPE_ORDER if c.get("ok",false) else ([] as Array[int])
	for index: int in range(types.size()):
		var type_id: int=types[index]
		var on: bool=type_id==_type
		var label: String=str(c.get("type_labels",{}).get(type_id,""))
		var spec: Dictionary={"Panel/Btn_Normal":{"visible":not on,"activate":Callable(self,"_select_type").bind(type_id)},"Panel/Btn_Pressed":{"visible":on,"activate":Callable(self,"_select_type").bind(type_id)},"Btn_Normal/Label":{"role":"source_text","text":label},"Btn_Pressed/Label":{"role":"source_text","text":label},"Panel/Sp_Lock":{"visible":false},"Panel/Sprite_New":{"visible":_type_waiting(runtime,c,type_id)},"Panel/Sp_Event":{"visible":false}}
		var button_out: Dictionary={}
		var built: Dictionary=_tree.scene_of(ROW_BUTTON,spec,button_out,reads)
		if not built.get("ok",false):return built
		_buttons[type_id]=[built.scene,button_out]
		_tree.add_row(buttons.content,ROW_BUTTON,built.scene,index,buttons.size,0.0,reads)
	# Mission rows: receivable first, then in progress, then received.
	_list=_tree.list_content(root,out,TAB_MISSION,"Nd_List/ListView",reads)
	if not _list.get("ok",false):return _list
	_content=_list.content
	var filled: Dictionary=_fill_rows(staged.rows,reads)
	if not filled.get("ok",false):return filled
	return {"ok":true,"type":_type,"rows":filled.rows,"buttons":types.size(),"pictures":pictures+int(filled.pictures)}

## The mission rows. A row whose mission did not change keeps its nodes; the
## others take the nodes of an old row of the same kind, or new ones.
func _fill_rows(rows: Array, reads: Dictionary) -> Dictionary:
	var pictures: int=0
	var previous: Array=_row_scenes
	_row_scenes=[]
	var ordered: Array[Dictionary]=[]
	for status: Array in [["receivable"],["progress","refused"],["claimed"]]:
		for row: Dictionary in rows:
			if row.status in status:ordered.append(row)
	var entries: Array=[]
	for row: Dictionary in ordered:
		var kept: Array=previous.filter(func(entry: Dictionary) -> bool:return entry.row==row)
		entries.append(kept[0] if not kept.is_empty() else {})
		if not kept.is_empty():previous.erase(kept[0])
	for index: int in range(ordered.size()):
		var row: Dictionary=ordered[index]
		var entry: Dictionary=entries[index]
		if entry.is_empty():
			var member: String=ROW_COMPLETE if row.status=="claimed" else (ROW_REWARD if row.status=="receivable" else ROW_PROGRESS)
			for old: Dictionary in previous:
				if old.member==member:entry=old
			previous.erase(entry)
			if entry.is_empty():entry={"member":member}
			entry["row"]=row
			var spec: Dictionary=_row_spec(entry)
			if entry.has("scene"):
				for suffix: String in spec:
					var located: Dictionary=RoutineTree.locate(entry.scene,entry.out,suffix)
					if not located.get("ok",false) or not RoutineTree.apply(located.player,located.offset,spec[suffix]):return {"ok":false,"error":"source_routine_row_update_failed","suffix":suffix}
			else:
				entry["out"]={}
				var built: Dictionary=_tree.scene_of(member,spec,entry.out,reads)
				if not built.get("ok",false):return built
				entry["scene"]=built.scene
				_tree.add_row(_list.content,member,built.scene,index,_list.size,0.0,reads)
			if _reward_picture(entry.scene,entry.out,"Common_Slim_ItemSlot/Sp_IconSample",row.rewards):pictures+=1
		entry.scene.position.y=-_list.size.y+ROW_HEIGHT*(float(index)+0.5)
		_row_scenes.append(entry)
	for entry: Dictionary in previous:
		entry.scene.hide()
		entry.scene.queue_free()
	_scroll_min=minf(0.0,_list.size.y-ROW_HEIGHT*float(ordered.size()))
	_scroll=clampf(_scroll,_scroll_min,0.0)
	_content.position.y=_scroll
	return {"ok":true,"rows":ordered.size(),"pictures":pictures}

## The live values of a mission row. Its buttons read `entry`, whose mission
## changes when the row's nodes take another one.
func _row_spec(entry: Dictionary) -> Dictionary:
	var row: Dictionary=entry.row
	var amount: int=maxi(1,int(row.amount))
	var goal: String=str(row.goal_text) if not str(row.goal_text).is_empty() else str(row.scenario)
	var detail: String="%s (%d/%d)" % [goal,int(row.progress),int(row.amount)] if int(row.amount)>0 else goal
	# Blessing points next to an item reward (the slot shows the item).
	var blessing: int=0
	for reward: Dictionary in row.rewards:
		if reward.kind=="blessing" and _slot_reward(row.rewards).kind!="blessing":blessing+=int(reward.amount)
	if blessing>0:detail+=" · 아인하사드의 축복 %d" % blessing
	var spec: Dictionary={"Panel/Label":{"role":"source_text","text":str(row.title) if not str(row.title).is_empty() else str(row.scenario)},"Panel/Label_1":{"role":"source_text","text":detail},"Panel/Gauge":{"role":"source_percent","percent":100.0*float(row.progress)/float(amount)},"Panel":{"input":Callable(self,"_list_input")}}
	_slot_spec(spec,"Common_Slim_ItemSlot/",row.rewards)
	spec["Common_Slim_ItemSlot/Btn"]={"activate":func() -> Dictionary:return _reward_pressed(_slot_reward(entry.row.rewards))}
	match str(entry.member):
		ROW_PROGRESS:
			spec["Panel/Label_Progress"]={"role":"source_text","text":"진행 중" if row.status=="progress" else "진행 불가"}
			spec["Panel/Button_Into"]={"visible":false}
		ROW_REWARD:
			spec["Panel/Button"]={"activate":func() -> Dictionary:return _claim(int(entry.row.id))}
			spec["Panel/Sprite_New"]={"visible":true}
	return spec

func _reward_picture(root: Node2D, out: Dictionary, suffix: String, rewards: Array) -> bool:
	var world: Object=_world.get_ref() if _world!=null else null
	var reward: Dictionary=_slot_reward(rewards)
	if world==null or reward.is_empty():return false
	var located: Dictionary=RoutineTree.locate(root,out,suffix)
	if not located.get("ok",false):return false
	if reward.kind=="blessing":return IconScenes.show_item(located.player,located.offset,IMAGES.resolve_asset(BLESSING_ASSET),_hud.get_ref())
	if _tree.picture(located.player,located.offset,world._catalog_item_from_source_id("m523:item:%d" % int(reward.item_class_id))):return true
	# An item without a catalog record still has its original icon.
	return IconScenes.show_item(located.player,located.offset,Choices.describe_choice_icon(int(reward.item_class_id),str(reward.name)),_hud.get_ref())

## A tap on a reward slot: an item opens its original item information popup,
## blessing points are named.
func _reward_pressed(reward: Dictionary) -> Dictionary:
	if reward.is_empty():return {"ok":true,"handled":false}
	if reward.kind=="item":return _reward_info(int(reward.item_class_id))
	_report({"ok":true,"detail":"아인하사드의 축복 +%s" % Kit._number(int(reward.amount))})
	return {"ok":true,"named":true}

func _complete_reward_pressed() -> Dictionary:
	return _reward_pressed(_slot_reward(_complete.get("rewards",[])))

func _claim_complete() -> Dictionary:
	return _claim(int(_complete.get("id",0)))

func _reward_info(item_class_id: int) -> Dictionary:
	return RewardInfo.toggle(_hud.get_ref() if _hud!=null else null,item_class_id)

func _select_type(type_id: int) -> Dictionary:
	_type=type_id
	_scroll=0.0
	if update_in_place(_world.get_ref() if _world!=null else null):return {"ok":true,"type":type_id}
	if _refresh.is_valid():_refresh.call()
	return {"ok":true,"type":type_id}

func _claim(id: int) -> Dictionary:
	var runtime: Object=_runtime()
	if runtime==null:return {"ok":false}
	var result: Dictionary=runtime.claim(id)
	_report(result)
	if _refresh.is_valid():_refresh.call()
	return result

## 모두 받기: every receivable mission of the type in one claim. When that
## batch is refused (one mission's reward cannot be given), each mission is
## received on its own: the others pay once, a refused one stays open with
## its reason (user decision 2026-12-23). The claim itself, its rules and
## its one-save transaction stay world.routines.claim / claim_all.
func _claim_all() -> Dictionary:
	var runtime: Object=_runtime()
	if runtime==null:return {"ok":false}
	var ids: Array=[]
	for id: int in runtime.contract().get("by_type",{}).get(_type,[]):
		if runtime.receivable(id):ids.append(id)
	var result: Dictionary=runtime.claim_all(_type)
	if not result.get("ok",false) and ids.size()>1:result=_claim_each(runtime,ids,str(result.get("error","")))
	last_claim=result
	_report(result)
	if _refresh.is_valid():_refresh.call()
	return result

func _claim_each(runtime: Object, ids: Array, batch_error: String) -> Dictionary:
	var claimed: Array=[]
	var kept: Array=[]
	for id: int in ids:
		if not runtime.receivable(id):continue
		var one: Dictionary=runtime.claim(id)
		if one.get("ok",false):claimed.append(id)
		else:kept.append({"id":id,"error":str(one.get("error",""))})
	if claimed.is_empty():return {"ok":false,"error":batch_error if kept.is_empty() else str(kept[0].error),"kept":kept}
	var detail: String="미션 보상 %d건 수령" % claimed.size()
	if not kept.is_empty():detail+=" · %d건 보존: %s" % [kept.size(),str(kept[0].error)]
	return {"ok":true,"claimed":claimed,"kept":kept,"detail":detail}

func _report(result: Dictionary) -> void:
	var hud: Object=_tree.hud.get_ref() if _tree!=null and _tree.hud!=null else null
	if hud!=null and hud.has_method("show_message"):hud.show_message(str(result.get("detail","")) if result.get("ok",false) else str(result.get("error","")))

func _list_input(event: InputEvent) -> void:
	if not is_instance_valid(_content):return
	if event is InputEventScreenTouch or (event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT):
		_drag=event.pressed
		return
	var delta: float=0.0
	if event is InputEventScreenDrag:delta=event.relative.y
	elif event is InputEventMouseMotion and _drag:delta=event.relative.y
	elif event is InputEventMouseButton and event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
		delta=ROW_HEIGHT*(1.0 if event.button_index==MOUSE_BUTTON_WHEEL_UP else -1.0)
	if delta==0.0:return
	var scale_y: float=absf(_content.get_global_transform_with_canvas().get_scale().y)
	if scale_y>0.0 and not event is InputEventMouseButton:delta/=scale_y
	_scroll=clampf(_scroll+delta,_scroll_min,0.0)
	_content.position.y=_scroll
