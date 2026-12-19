extends "res://scripts/ui/original_ui/source_main_window_kit.gd"
## The original 523 수호성 window: SkillTree_All (frame, title, close, the six
## star tabs 조우·아툰·질리언·크리스터·이실로테·케레니스, 분류 발동 스킬,
## the star's name, 수호성 초기화 with its price and tip) with the selected
## star's connection graph in ScrollView_SkillTree: every slot is the original
## SkillTree_Icon_Skill (발동·사용 스킬) or SkillTree_Icon_Bonus (능력치) at
## its SkillTreeSlot UIPosX / UIPosY cell,
## playing its original Fx_Loop_Yellow (opened), Fx_Slot_Off (closed) or
## Fx_Represent (분류 발동 스킬) clip; each prerequisite link is the
## original SkillTree_Icon_Line piece stretched and turned between the two
## slot centres (Nd_Normal when both are open). The cell pitch is not in the
## original data: data/growth/guardian_window_layout.json (TWILIGHT 추정,
## docs/GUARDIAN_WINDOW523_LAYOUT.md).
## The info panel lists the star's opened slots (SkillTree_Text_Buff01: name
## and effect, Lv) in ListView_1. A slot tap opens the original slot info
## popup (SkillTree_Popup_SkillInfo_Layout): name, Lv, cost, prerequisites,
## effect and detail lines (SkillTree_Text_02 in ListView_Info), the
## 수호성 마법발동 스킬 설정 ON / OFF of an opened skill slot, 닫기 and 활성화.
## Every rule stays with world.growth: 수호성 초기화, 활성화 and 대표 지정 are
## its quote -> HUD confirmation -> execute; the card choice after 활성화 opens
## the original 수호성 찾기 window (source_main_guardian_find_window). An
## opened passive skill can enter the original 강화 window. The existing
## view also provides the cast action for equipped active guardian skills.
const ROOT="UI/SkillTree/SkillTree_All.csb"
const ICON_SKILL="UI/SkillTree/SkillTree_Icon_Skill.csb"
const ICON_BONUS="UI/SkillTree/SkillTree_Icon_Bonus.csb"
const LINE="UI/SkillTree/SkillTree_Icon_Line.csb"
const INFO_ROW="UI/SkillTree/SkillTree_Text_02.csb"
const EFFECT_ROW="UI/SkillTree/SkillTree_Text_Buff01.csb"
const POPUP="SkillTree_Popup_SkillInfo_Layout"
const GrowthView=preload("res://scripts/growth/growth_view.gd")
const LAYOUT_PATH="res://data/growth/guardian_window_layout.json"
const GRAPH_REUSE_SECONDS: float=8.0
const GRAPH_CLIP_META: StringName=&"guardian_graph_clip"
const GRAPH_ITEM_META: StringName=&"guardian_graph_item"
## growth guardian id -> original tab button (SkillTreeCategory.Name).
const STARS={"joe":"Zoewoo","atun":"Atune","gillian":"Zillian","christ":"Crister","isilote":"Ecilote","kerenis":"Kerenis"}
var selected: String="joe"
## The slot whose info popup is open ("" = closed).
var info: String=""
var _layout: Dictionary={}
var _graph: Node2D
var _graph_rows: Array=[]
var _graph_inputs: Array=[]
var _graph_summary: Dictionary={}
var _graph_x: float=0.0
var _graph_min: float=0.0
var _graph_drag: bool=false
var _graph_parked: bool=false
var _graph_lease: int=0
## While the window is open: graphs of recently shown stars, hidden and
## stopped outside the window, star -> {graph, rows, inputs, summary}. A tab
## change back to one of them shows the same unchanged slots.
const GRAPH_CACHE_STARS: int=4
var _graph_cache: Dictionary={}
## Idle prebuild of the neighbouring tabs' graphs (a few slots per frame).
const PREBUILD_BUDGET_USEC: int=3000
const MEMORY_PRESSURE=preload("res://scripts/boot/memory_pressure.gd")
var _prebuild_generation: int=0
const FRAME_HITCH=preload("res://scripts/boot/frame_hitch_log.gd")
## The spec of the mounted window, and the popup's own keys (_restage).
var _next_spec: Dictionary={}
var _shown_spec: Dictionary={}
var _popup_keys: Dictionary={}
var _list_rows: Dictionary={}
const EFFECT_LIST="Nd_SkillTreeInfo/ListView_1"
const INFO_LIST=POPUP+"/Nd_SkillInfo/Nd_Skill/ListView_Info"

func required_members() -> Array[String]:
	return [ROOT,ICON_SKILL,ICON_BONUS,LINE]

func _root_member() -> String:
	return ROOT

func _runtime() -> Object:
	var owner: Object=world()
	return owner.get("growth") if owner!=null else null

static func layout() -> Dictionary:
	var parsed: Variant=JSON.parse_string(FileAccess.get_file_as_string(LAYOUT_PATH))
	return parsed if parsed is Dictionary else {}

func open(parent: Node, id: String="") -> Dictionary:
	var runtime: Object=_runtime()
	if runtime==null or runtime.config.get("guardians",[]).is_empty():return _fail("source_guardian_window_runtime_unavailable")
	_layout=layout()
	if float(_layout.get("column_pitch",0))<=0.0 or float(_layout.get("row_pitch",0))<=0.0:return _fail("source_guardian_window_layout_unavailable")
	if STARS.has(id):selected=id
	_graph_x=0.0
	info=""
	return open_window(parent)

func close() -> void:
	_prebuild_generation+=1
	_clear_graph_cache()
	if is_open() and is_instance_valid(_graph):
		var parent: Node=_scene.get_parent()
		if is_instance_valid(parent) and parent.is_inside_tree():
			# Keep only the last graph for a quick reopen. The panel, its
			# actions and quotes are always created from the current state.
			_graph.hide()
			_graph.process_mode=Node.PROCESS_MODE_DISABLED
			_graph.reparent(parent,false)
			_graph_drag=false
			_graph_parked=true
			_graph_lease+=1
			parent.get_tree().create_timer(GRAPH_REUSE_SECONDS).timeout.connect(_expire_graph.bind(_graph_lease))
	super.close()

func _expire_graph(lease: int) -> void:
	if lease==_graph_lease:discard_parked_graph()

func _clear_graph_cache() -> void:
	for star: String in _graph_cache:
		var graph: Variant=_graph_cache[star].graph
		if is_instance_valid(graph):graph.queue_free()
	_graph_cache.clear()

## Keeps the shown graph of another star for a quick tab change back.
func _cache_graph(parent: Node) -> void:
	if not is_instance_valid(_graph) or _graph_parked or _graph_inputs.is_empty() or not is_instance_valid(parent):return
	var star: String=str(_graph_inputs[0])
	_graph.hide()
	_graph.process_mode=Node.PROCESS_MODE_DISABLED
	# The mounted window stays during _restage: the graph stays in its
	# scroll content (no tree exit / entry of every slot). A full build
	# moves it out of the window that is about to be freed.
	if not _restaging:_graph.reparent(parent,false)
	var previous: Variant=_graph_cache.get(star)
	if previous!=null and is_instance_valid(previous.graph) and previous.graph!=_graph:previous.graph.queue_free()
	_graph_cache.erase(star)
	_graph_cache[star]={"graph":_graph,"rows":_graph_rows,"inputs":_graph_inputs,"summary":_graph_summary}
	while _graph_cache.size()>GRAPH_CACHE_STARS:
		var oldest: String=_graph_cache.keys()[0]
		if is_instance_valid(_graph_cache[oldest].graph):_graph_cache[oldest].graph.queue_free()
		_graph_cache.erase(oldest)
	_graph=null
	_graph_rows=[]
	_graph_inputs=[]
	_graph_summary={}

## A cached graph of this star with the same inputs becomes the current
## graph, restored like a parked one (shown, clips restarted) in _fill.
func _take_cached_graph(cached: Variant, rows: Array, inputs: Array) -> bool:
	if cached==null:return false
	var graph: Variant=cached.graph
	if not is_instance_valid(graph):return false
	if not is_same(cached.rows,rows) or cached.inputs!=inputs or (graph.get_parent()!=_parent.get_ref() and not (_restaging and graph.get_parent()==_graph_content())):
		graph.queue_free()
		return false
	_discard_parked()
	_graph=graph
	_graph_rows=cached.rows
	_graph_inputs=cached.inputs
	_graph_summary=cached.summary
	_graph_parked=true
	FRAME_HITCH.count("growth.guardian_graph_reused")
	return true

func discard_parked_graph() -> void:
	_clear_graph_cache()
	_discard_parked()

func _discard_parked() -> void:
	if not _graph_parked:return
	if is_instance_valid(_graph):_graph.queue_free()
	_graph=null
	_graph_parked=false
	_graph_rows=[]
	_graph_inputs=[]
	_graph_summary={}

func _group(runtime: Object) -> Dictionary:
	for group: Dictionary in runtime.config.guardians:
		if str(group.id)==selected:return group
	return {}

func _spec() -> Dictionary:
	var runtime: Object=_runtime()
	var group: Dictionary=_group(runtime)
	var spec: Dictionary={}
	for name: String in ["Nd_Gauge","Nd_Message","Label_Time","Fx_Img_BG_Particle"]:spec[name]={"exclude":true}
	# The slot popup stays an unbuilt hidden slot until a slot is chosen
	# (bind_lazy_project), then it is shown and hidden in place.
	if not _rows_available():spec[POPUP]={"exclude":true}
	elif info.is_empty():spec[POPUP]={"visible":false,"defer_until_shown":true,"lazy_bind":true}
	else:_popup_spec(runtime,spec)
	for id: String in STARS:
		var on: bool=id==selected
		spec["ListView_Tab/Btn_"+STARS[id]]={"activate":Callable(self,"_select").bind(id)}
		spec["ListView_Tab/Btn_"+STARS[id]+"/On"]={"visible":on}
		spec["ListView_Tab/Btn_"+STARS[id]+"/Off"]={"visible":not on}
	spec["Nd_TopMenu/Btn_Close"]={"activate":Callable(self,"_close_requested")}
	var representative: String=runtime.guardian_representative(int(group.get("category_id",0)))
	var rep_name: String=str(runtime.node(representative).get("name","")) if not representative.is_empty() else "미설정"
	spec["Nd_TopMenu/Label"]={"role":"source_text","text":"수호성 마법 발동 스킬 : %s (%s)" % [str(group.get("name","")),rep_name]}
	spec["Nd_TopMenu/Nd_Point/Label"]={"role":"source_text","text":_number(int(runtime.world.inventory.get("수호석",0)) if runtime.world!=null else 0)}
	spec["Nd_SkillTreeInfo/Label_Name"]={"role":"source_text","text":_spaced(str(group.get("name","")))}
	spec["Nd_SkillTreeInfo/Btn_HelpBox"]={"visible":false}
	spec["ScrollView_SkillTree"]={"role":"source_scroll","input":Callable(self,"_graph_input")}
	var offer: Dictionary=runtime.quote("guardian_reset",selected)
	var can_reset: bool=bool(offer.get("ok",false))
	# Nd_Button (authored hidden) shows once the star has a reset to offer;
	# the slot guide shares its place.
	spec["Nd_Button"]={"visible":can_reset}
	spec["Label_Guide"]={"visible":not can_reset}
	spec["Nd_Button/Btn_Reset"]={"activate":Callable(self,"_reset"),"displaystate":can_reset}
	spec["Nd_Button/Btn_Reset/Normal"]={"visible":can_reset}
	spec["Nd_Button/Btn_Reset/Disabled"]={"visible":not can_reset}
	spec["Nd_Button/Btn_Reset/Text_Price"]={"role":"source_text","text":_number(int(runtime.guardian_source.constant("InitializeCost")))}
	_next_spec=spec
	return spec

static func _spaced(name: String) -> String:
	return name.substr(0,1)+" "+name.substr(1,1) if name.length()==2 else name

func _fill(root: Node2D, out: Dictionary) -> Dictionary:
	var runtime: Object=_runtime()
	var group: Dictionary=_group(runtime)
	var located: Dictionary=_locate(root,out,"ScrollView_SkillTree")
	if not located.get("ok",false):return located
	var scroll: Variant=located.player.source_nodes.get(located.offset)
	var content: Variant=(scroll as Node).find_child("SourceOriginalScrollContent",true,false) if is_instance_valid(scroll) else null
	if not content is Node2D:return _fail("source_guardian_window_graph_missing")
	var graph_inputs: Dictionary=_graph_inputs_of(runtime,group)
	var rows: Array=graph_inputs.rows
	var opened: Dictionary=graph_inputs.opened
	var representative: String=graph_inputs.representative
	var inputs: Array=graph_inputs.inputs
	var reuse: bool=(is_open() or _graph_parked) and is_instance_valid(_graph) and is_same(_graph_rows,rows) and _graph_inputs==inputs
	if reuse and _graph_parked:reuse=_graph.get_parent()==_parent.get_ref()
	# The same star after an action in the open window (활성화, 대표 설정,
	# reset): only the slots and lines whose state changed are built again.
	# A graph parked by a close is rebuilt when its state changed meanwhile.
	if not reuse and is_open() and not _graph_parked and is_instance_valid(_graph) and is_same(_graph_rows,rows):
		var patch_phase: int=FRAME_HITCH.now()
		var patched: Dictionary=_patch_graph(_graph,rows,_graph_inputs,inputs)
		if patched.get("ok",false):
			_graph_summary=patched.summary
			_graph_inputs=inputs
			reuse=true
			FRAME_HITCH.detail("growth.guardian_graph_patch",patch_phase)
	if not reuse and is_open():
		var cached: Variant=_graph_cache.get(selected)
		_graph_cache.erase(selected)
		# Another star's shown graph stays for a quick tab change back.
		if is_instance_valid(_graph) and not _graph_parked and not _graph_inputs.is_empty() and str(_graph_inputs[0])!=selected:
			_cache_graph(_parent.get_ref())
		reuse=_take_cached_graph(cached,rows,inputs)
	var graph: Node2D=_graph
	var summary: Dictionary=_graph_summary
	var phase: int=FRAME_HITCH.now()
	if not reuse:
		graph=Node2D.new()
		graph.name="GuardianGraph"
		(content as Node2D).add_child(graph)
		summary=_fill_graph(graph,rows,opened,representative)
		if not summary.get("ok",false):return summary
		phase=FRAME_HITCH.detail_next("growth.guardian_graph_build",phase)
	var effects: int=-1
	if _rows_available():
		var listed: Dictionary=_refill_list(root,out,EFFECT_LIST,_effect_rows(runtime,group))
		if not listed.get("ok",false):return listed
		effects=int(listed.rows)
		if not info.is_empty():
			var lines_info: Dictionary=_refill_list(root,out,INFO_LIST,_info_rows(runtime,info))
			if not lines_info.get("ok",false):return lines_info
	phase=FRAME_HITCH.detail_next("growth.guardian_lists",phase)
	# A slot popup changes the details, not the graph. Keep the live
	# scroll position and move the existing graph after the new detail bound.
	if reuse:
		if graph.get_parent()!=content:graph.reparent(content,false)
		if _graph_parked:
			_graph_parked=false
			graph.process_mode=Node.PROCESS_MODE_INHERIT
			# The same authored first frame as a fresh graph on entry.
			for slot: Node2D in graph.get_children():
				if not slot.has_meta(GRAPH_CLIP_META):continue
				var clip: String=slot.get_meta(GRAPH_CLIP_META)
				slot.play(clip,clip!="Fx_Slot_Off")
			graph.show()
		FRAME_HITCH.detail("growth.guardian_graph_restore",phase)
	else:_discard_parked()
	_graph=graph
	_graph_rows=rows
	_graph_inputs=inputs
	_graph_summary=summary
	# The authored scroll extent of this mounted window (read once per build).
	if _extent_root!=root.get_instance_id():
		_scroll_extent=_node_size(out,"ScrollView_SkillTree")
		_extent_root=root.get_instance_id()
	_graph_min=minf(0.0,_scroll_extent.x-float(summary.width))
	_graph_x=clampf(_graph_x,_graph_min,0.0)
	graph.position.x=_graph_x
	_shown_spec=_next_spec
	_schedule_prebuild()
	return {"ok":true,"selected":selected,"slots":summary.slots,"clips":summary.clips,"lines":summary.lines,
		"width":summary.width,"effects":effects,"info":info}

## What a star's graph is built from; equal inputs give an equal graph.
func _graph_inputs_of(runtime: Object, group: Dictionary) -> Dictionary:
	var rows: Array=group.get("nodes",[])
	var owned: Array=runtime.state.get("nodes",[])
	var opened: Dictionary={}
	for row: Dictionary in rows:
		if owned.has(row.id):opened[row.id]=true
	var representative: String=runtime.guardian_representative(int(group.get("category_id",0)))
	return {"rows":rows,"opened":opened,"representative":representative,
		"inputs":[str(group.get("id","")),opened,representative,_layout,_pack.get_instance_id(),_pack.manifest_sha256,_pack.root]}

func _fill_graph(graph: Node2D, rows: Array, opened: Dictionary, representative: String) -> Dictionary:
	var plan: Dictionary=_graph_plan(rows,opened,representative)
	var stepped: Dictionary=_graph_step(graph,plan,0)
	if not stepped.get("ok",false):return stepped
	return {"ok":true,"slots":plan.slots,"clips":plan.clips,"lines":plan.lines,"width":plan.width}

## The graph's lines, then its slots, as steps _graph_step builds in order.
func _graph_plan(rows: Array, opened: Dictionary, representative: String) -> Dictionary:
	var centres: Dictionary={}
	var width: float=0.0
	for node: Dictionary in rows:
		centres[str(node.id)]=cell_centre(_layout,int(node.get("ui_x",1)),int(node.get("ui_y",1)))
		width=maxf(width,(centres[str(node.id)] as Vector2).x+float(_layout.column_pitch)*0.5)
	var items: Array=[]
	for node: Dictionary in rows:
		for prerequisite: Variant in node.get("prerequisites",[]):
			if not centres.has(str(prerequisite)):continue
			items.append({"line":true,"ids":[str(prerequisite),str(node.id)],"from":centres[str(prerequisite)],"to":centres[str(node.id)],"both":opened.has(str(node.id)) and opened.has(str(prerequisite))})
	for node: Dictionary in rows:items.append({"line":false,"node":node})
	return {"centres":centres,"width":width,"items":items,"next":0,"opened":opened,"representative":representative,"lines":0,"slots":0,"clips":0}

## Builds the plan's next steps into `graph`, until `deadline` (ticks usec;
## 0 = all of them). {"ok":true,"done":bool} or a build failure.
func _graph_step(graph: Node2D, plan: Dictionary, deadline: int) -> Dictionary:
	var items: Array=plan.items
	var centres: Dictionary=plan.centres
	var opened: Dictionary=plan.opened
	var representative: String=plan.representative
	while int(plan.next)<items.size():
		if deadline>0 and int(plan.next)>0 and Time.get_ticks_usec()>=deadline:return {"ok":true,"done":false}
		var index: int=int(plan.next)
		plan.next=index+1
		var built: Dictionary=_graph_item(graph,plan,index)
		if not built.get("ok",false):return built
		if items[index].line:plan.lines=int(plan.lines)+1
		else:
			if built.scene.has_meta(GRAPH_CLIP_META):plan.clips=int(plan.clips)+1
			plan.slots=int(plan.slots)+1
	return {"ok":true,"done":true}

## One line or slot of the plan added to `graph`, positioned and playing
## its clip, tagged with its step (GRAPH_ITEM_META) for _patch_graph.
func _graph_item(graph: Node2D, plan: Dictionary, index: int) -> Dictionary:
	var item: Dictionary=plan.items[index]
	var centres: Dictionary=plan.centres
	var opened: Dictionary=plan.opened
	var representative: String=plan.representative
	if item.line:
		var line: Dictionary=_line(item.from,item.to,item.both)
		if line.get("ok",false):
			line.scene.set_meta(GRAPH_ITEM_META,index)
			graph.add_child(line.scene)
		return line
	var node: Dictionary=item.node
	var id: String=str(node.id)
	var skill: bool=str(node.get("kind",""))!="stat"
	var open_now: bool=opened.has(id)
	var clip: String="Fx_Represent" if id==representative else ("Fx_Loop_Yellow" if open_now else "Fx_Slot_Off")
	var spec: Dictionary={"Particle_1":{"exclude":true},"Particle_2":{"exclude":true}}
	var button_name: String="Btn_Icon_Skill" if skill else "Btn_Icon_Bonus"
	spec[button_name]={"activate":Callable(self,"_slot_pressed").bind(id)}
	var slot_nodes: Dictionary={}
	var member: String=ICON_SKILL if skill else ICON_BONUS
	var built: Dictionary=_scene_with_clip(member,spec,slot_nodes,"",clip)
	# Older packs could show a slot even when that animation was absent.
	if built.get("error")=="source_playback_clip_missing_or_invalid":built=_scene_of(member,spec,slot_nodes)
	if not built.get("ok",false):return built
	var located_button: Dictionary=_locate(built.scene,slot_nodes,button_name)
	if located_button.get("ok",false):
		var button_node: Node=located_button.player.source_nodes.get(located_button.offset)
		if is_instance_valid(button_node) and button_node.has_meta("source_button"):
			var button: Object=button_node.get_meta("source_button")
			if is_instance_valid(button):button.set_meta(Router.DRAG_META,Callable(self,"_graph_input"))
	var at: Vector2=centres[id]
	built.scene.position=Vector2(at.x,-at.y)
	built.scene.set_meta(GRAPH_ITEM_META,index)
	graph.add_child(built.scene)
	# The slot's own clips: Fx_Represent (분류 발동 스킬), Fx_Loop_Yellow
	# (opened) or Fx_Slot_Off (closed).
	if built.scene.play(clip,clip!="Fx_Slot_Off").get("ok",false):
		built.scene.set_meta(GRAPH_CLIP_META,clip)
	return built

## The graph of the same star and rows with other opened slots / another
## representative: the changed slots and the lines between changed state
## are replaced in place. {"ok":false} when the graph is not one built by
## this plan (then the caller builds a fresh one).
func _patch_graph(graph: Node2D, rows: Array, before: Array, after: Array) -> Dictionary:
	if before.size()!=after.size() or before.is_empty() or str(before[0])!=str(after[0]):return {"ok":false}
	for index: int in range(3,after.size()):
		if before[index]!=after[index]:return {"ok":false}
	var old_opened: Dictionary=before[1]
	var opened: Dictionary=after[1]
	var plan: Dictionary=_graph_plan(rows,opened,str(after[2]))
	var children: Dictionary={}
	for child: Node in graph.get_children():
		if child.has_meta(GRAPH_ITEM_META):children[int(child.get_meta(GRAPH_ITEM_META))]=child
	if children.size()!=(plan.items as Array).size():return {"ok":false}
	var changed: Dictionary={}
	for node: Dictionary in rows:
		if old_opened.has(node.id)!=opened.has(node.id):changed[str(node.id)]=true
	if str(before[2])!=str(after[2]):
		changed[str(before[2])]=true
		changed[str(after[2])]=true
	var replace: Array[int]=[]
	for index: int in (plan.items as Array).size():
		var item: Dictionary=plan.items[index]
		if item.line:
			var ids: Array=item.ids
			if (changed.has(ids[0]) or changed.has(ids[1])) and (old_opened.has(ids[0]) and old_opened.has(ids[1]))!=bool(item.both):replace.append(index)
		elif changed.has(str(item.node.id)):replace.append(index)
	var clips: int=0
	for index: int in replace:
		var built: Dictionary=_graph_item(graph,plan,index)
		if not built.get("ok",false):return {"ok":false}
		var old: Node=children[index]
		graph.move_child(built.scene,old.get_index())
		children[index]=built.scene
		graph.remove_child(old)
		old.queue_free()
	for index: int in children:
		if children[index].has_meta(GRAPH_CLIP_META) and not plan.items[index].line:clips+=1
	plan.lines=0
	for item: Dictionary in plan.items:
		if item.line:plan.lines=int(plan.lines)+1
	return {"ok":true,"replaced":replace.size(),"summary":{"ok":true,"slots":rows.size(),"clips":clips,"lines":plan.lines,"width":plan.width}}

## After a star is shown: the graphs of its neighbouring tabs are built in
## idle frames (PREBUILD_BUDGET_USEC each) into the tab cache, hidden and
## stopped, so a tab change to them restores instead of building. Any
## close / park / later fill / memory pressure stops the run.
func _schedule_prebuild() -> void:
	_prebuild_generation+=1
	if _graph_parked or MEMORY_PRESSURE.low:return
	_prebuild.call_deferred(_prebuild_generation)

func _prebuild_targets(runtime: Object) -> Array:
	var stars: Array=[]
	for group: Dictionary in runtime.config.get("guardians",[]):stars.append(str(group.id))
	var at: int=stars.find(selected)
	var targets: Array=[]
	for offset: int in [1,-1]:
		var index: int=at+offset
		if at>=0 and index>=0 and index<stars.size() and not _graph_cache.has(stars[index]):targets.append(stars[index])
	return targets

func _prebuild(generation: int) -> void:
	var tree: SceneTree=Engine.get_main_loop() as SceneTree
	if tree==null:return
	# The window is RefCounted: a caller that drops its last reference while
	# a prebuild frame is pending freed it under the suspended run ("Resumed
	# function '_prebuild()' after await, but class instance is gone"). The
	# run holds the window until its next frame check, which then stops it.
	var _held: RefCounted=self
	await tree.process_frame
	while generation==_prebuild_generation and is_open() and not _graph_parked and not MEMORY_PRESSURE.low:
		var runtime: Object=_runtime()
		var content: Node=_graph_content()
		if runtime==null or not content is Node2D:return
		var targets: Array=_prebuild_targets(runtime)
		if targets.is_empty():return
		var star: String=targets[0]
		var group: Dictionary={}
		for candidate: Dictionary in runtime.config.guardians:
			if str(candidate.id)==star:group=candidate
		var inputs: Dictionary=_graph_inputs_of(runtime,group)
		var graph:=Node2D.new()
		graph.name="GuardianGraphPrebuilt"
		graph.hide()
		graph.process_mode=Node.PROCESS_MODE_DISABLED
		content.add_child(graph)
		var plan: Dictionary=_graph_plan(inputs.rows,inputs.opened,inputs.representative)
		while true:
			var phase: int=FRAME_HITCH.now()
			var stepped: Dictionary=_graph_step(graph,plan,Time.get_ticks_usec()+PREBUILD_BUDGET_USEC)
			FRAME_HITCH.detail("growth.guardian_graph_prebuild",phase)
			if not stepped.get("ok",false):
				graph.queue_free()
				return
			if stepped.done:break
			await tree.process_frame
			if generation!=_prebuild_generation or not is_open() or _graph_parked or MEMORY_PRESSURE.low or not is_instance_valid(graph) or graph.get_parent()!=_graph_content():
				if is_instance_valid(graph):graph.queue_free()
				return
		# Inputs may have changed while building (an action): then it is dropped.
		var now: Dictionary=_graph_inputs_of(runtime,group)
		if now.inputs!=inputs.inputs or _graph_cache.has(star) or (is_instance_valid(_graph) and str(_graph_inputs[0] if not _graph_inputs.is_empty() else "")==star):
			graph.queue_free()
			return
		_graph_cache[star]={"graph":graph,"rows":inputs.rows,"inputs":inputs.inputs,
			"summary":{"ok":true,"slots":plan.slots,"clips":plan.clips,"lines":plan.lines,"width":plan.width}}
		while _graph_cache.size()>GRAPH_CACHE_STARS:
			var oldest: String=_graph_cache.keys()[0]
			if is_instance_valid(_graph_cache[oldest].graph):_graph_cache[oldest].graph.queue_free()
			_graph_cache.erase(oldest)
		await tree.process_frame

## Fills a list of this window. On the mounted window (_restage), rows
## that differ only in bound text / visibility keep their nodes; otherwise
## the previous rows go and the list is built as on a fresh window.
func _refill_list(root: Node2D, out: Dictionary, suffix: String, rows: Array) -> Dictionary:
	var shown: Dictionary=_list_rows.get(suffix,{})
	if _restaging and not shown.is_empty() and (shown.rows as Array).size()==rows.size():
		var kept: bool=true
		for index: int in rows.size():
			var scene: Variant=shown.scenes[index]
			if not is_instance_valid(scene) or str(shown.rows[index].member)!=str(rows[index].member) \
					or not _same_unbound(shown.rows[index].spec,rows[index].spec):
				kept=false
				break
		if kept:
			for index: int in rows.size():
				if not _apply_changed_bindings(shown.scenes[index],shown.outs[index],shown.rows[index].spec,rows[index].spec):
					kept=false
					break
		if kept:
			shown.rows=rows
			return {"ok":true,"rows":rows.size()}
	for scene: Variant in shown.get("scenes",[]):
		if is_instance_valid(scene):
			scene.hide()
			scene.queue_free()
	_list_rows.erase(suffix)
	var listed: Dictionary=_fill_list(root,out,suffix,rows)
	if listed.get("ok",false):_list_rows[suffix]={"rows":rows,"scenes":listed.get("scenes",[]),"outs":listed.get("outs",[])}
	return listed

## The row members of the effect list and the popup (absent in older packs).
func _rows_available() -> bool:
	var scenes: Dictionary=_pack.manifest.get("scenes",{}) if _pack!=null else {}
	return scenes.has(INFO_ROW) and scenes.has(EFFECT_ROW)

## ListView_1: the star's opened slots, one SkillTree_Text_Buff01 each.
func _effect_rows(runtime: Object, group: Dictionary) -> Array:
	var opened: Array=runtime.state.get("nodes",[])
	var rows: Array=[]
	for node: Dictionary in group.get("nodes",[]):
		var id: String=str(node.id)
		if not opened.has(id):continue
		# A skill slot by its name, an ability slot by its current effect.
		var effect: Dictionary=runtime.guardian_source.effects(id,runtime.guardian_level(id)) if runtime.guardian_source.has_node(id) else {}
		var text: String=GrowthView.effect_text(runtime,effect) if str(node.get("kind",""))=="stat" and not effect.is_empty() else str(node.get("name",id))
		rows.append({"member":EFFECT_ROW,"spec":{"Nd_Effect/On":{"visible":true},"Nd_Effect/Off":{"visible":false},
			"On/Label_Dsc":{"role":"source_text","text":text},"On/Label_Level":{"role":"source_text","text":"Lv.%d" % runtime.guardian_level(id),"visible":int(node.get("max_level",0))>0}}})
	return rows

## The slot info popup: title, buttons and the representative ON / OFF.
func _popup_spec(runtime: Object, spec: Dictionary) -> void:
	var row: Dictionary=runtime.node(info)
	var opened: bool=(runtime.state.get("nodes",[]) as Array).has(info)
	var skill: bool=str(row.get("kind",""))!="stat"
	var before: Array=spec.keys()
	spec[POPUP]={"visible":true,"defer_until_shown":true,"lazy_bind":true}
	_popup_spec_rows(runtime,spec,row,opened,skill)
	for key: Variant in spec:
		if key not in before and key!=POPUP:_popup_keys[key]=true

func _popup_spec_rows(runtime: Object, spec: Dictionary, row: Dictionary, opened: bool, skill: bool) -> void:
	for name: String in ["Fx_Popup_RightBottom","Fx_Popup_LeftUp","Nd_Skill/Common_Slot","Nd_Skill/Label_Probability"]:spec[POPUP+"/"+name if not name.begins_with("Nd_Skill") else name]={"exclude":true}
	spec[POPUP+"/Btn_Close"]={"activate":Callable(self,"_close_info")}
	# The authored touch on the popup title only keeps taps inside the popup.
	spec["Nd_SkillInfo/Label_Title"]={"input":Callable(self,"_ignore_input")}
	spec["Nd_SkillInfo/Btn_No"]={"activate":Callable(self,"_close_info")}
	var name: String=str(row.get("name",info))
	if int(row.get("max_level",0))>0:name+="  Lv.%d / %d" % [runtime.guardian_level(info),int(row.max_level)]
	spec["Nd_Skill/Label_SkillName"]={"role":"source_text","text":name}
	# Opened slots use the same authored info popup for 강화 or 시전.
	var activate: Dictionary=runtime.quote("activate",info) if not opened else {}
	var ok: bool=opened or bool(activate.get("ok",false))
	var label: String="활성화"
	if opened:
		if str(row.get("kind",""))=="active":label="사용 스킬 시전"
		else:label="수호성 강화" if int(row.get("max_level",0))>runtime.guardian_level(info) else "수호성 정보"
	spec["Nd_SkillInfo/Btn_Ok"]={"activate":Callable(self,"_info_ok"),"displaystate":ok}
	spec["Btn_Ok/Normal"]={"visible":ok}
	spec["Btn_Ok/Disabled"]={"visible":not ok}
	spec["Btn_Ok/Normal/Label"]={"role":"source_text","text":label}
	spec["Btn_Ok/Disabled/Label"]={"role":"source_text","text":label}
	# 수호성 마법발동 스킬 설정 (분류 발동 스킬) for an opened skill slot.
	var represent: bool=opened and skill
	var current: bool=runtime.guardian_representative(int(row.get("category_id",0)))==info
	spec["Nd_Skill/Nd_Represent"]={"visible":represent}
	spec["Nd_On/Btn_Active_On"]={"visible":current,"activate":Callable(self,"_ignore")}
	spec["Nd_On/Btn_Active_Off"]={"visible":not current,"activate":Callable(self,"_represent")}
	spec["Nd_Off/Btn_Inactive_On"]={"visible":not current,"activate":Callable(self,"_ignore")}
	spec["Nd_Off/Btn_Inactive_Off"]={"visible":current,"activate":Callable(self,"_ignore")}

## ListView_Info: the slot's lines from the existing guardian source, one
## SkillTree_Text_02 (title + description) each.
func _info_rows(runtime: Object, id: String) -> Array:
	var row: Dictionary=runtime.node(id)
	var lines: Array=[]
	var level: int=runtime.guardian_level(id)
	if runtime.guardian_source.has_node(id):
		lines.append(["비용","1회 수호석 %d개 · 카드 %d장" % [int(row.get("cost",0)),int(row.get("cards",0))]])
		var previous: Array[String]=[]
		for prerequisite: Variant in row.get("prerequisites",[]):previous.append(str(runtime.node(str(prerequisite)).get("name","")))
		lines.append(["선행","없음" if previous.is_empty() else " → ".join(previous)])
		lines.append(["능력치",GrowthView.effect_text(runtime,runtime.guardian_source.effects(id,level))])
		var detail: String=runtime.guardian_source.detail(id,level)
		if not detail.is_empty():lines.append(["효과",detail])
		if int(row.get("max_level",0))>level:lines.append(["다음 강화",runtime.guardian_source.detail(id,level+1)])
	var rows: Array=[]
	for line: Array in lines:
		rows.append({"member":INFO_ROW,"spec":{"Nd_Skill":{"visible":true},"Nd_Bonus":{"visible":false},
			"Nd_Skill/Text_Title":{"role":"source_text","text":str(line[0])},"Nd_Skill/Text_Desc":{"role":"source_text","text":str(line[1])}}})
	return rows

## Slot centre in the graph's Cocos space (x right, y up from the bottom of
## the 430-high inner area) for SkillTreeSlot UIPosX / UIPosY.
static func cell_centre(values: Dictionary, x: int, y: int) -> Vector2:
	var first: Array=values.get("first_cell_center",[59.0,43.0])
	var height: float=float(values.get("inner_height",430.0))
	return Vector2(float(first[0])+float(x-1)*float(values.column_pitch),height-(float(first[1])+float(y-1)*float(values.row_pitch)))

## The original 32x8 line piece stretched and turned from `from` to `to`.
func _line(from: Vector2, to: Vector2, opened: bool) -> Dictionary:
	# State changes replace the graph. A line needs only its shown static face.
	var face: String="Nd_Normal" if opened else "Nd_Disable"
	var hidden: String="Nd_Disable" if opened else "Nd_Normal"
	var built: Dictionary=_scene_of(LINE,{face:{"visible":true},hidden:{"exclude":true},"Sprite_1":{"exclude":true}},{})
	if not built.get("ok",false):return built
	var delta: Vector2=to-from
	var scene: Node2D=built.scene
	scene.position=Vector2(from.x,-from.y)
	scene.rotation=-delta.angle()
	scene.scale=Vector2(delta.length()/float(_layout.get("line_tile_length",32.0)),1.0)
	return {"ok":true,"scene":scene}

func _graph_input(event: InputEvent) -> void:
	if not is_instance_valid(_graph):return
	if event is InputEventScreenTouch or (event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT):
		_graph_drag=event.pressed
		if event.pressed:_moved=0.0
		return
	var delta: float=0.0
	if event is InputEventScreenDrag:delta=event.relative.x
	elif event is InputEventMouseMotion and _graph_drag:delta=event.relative.x
	if delta==0.0:return
	var scale_x: float=absf(_graph.get_global_transform_with_canvas().get_scale().x)
	if scale_x>0.0:delta/=scale_x
	_moved+=absf(delta)
	_graph_x=clampf(_graph_x+delta,_graph_min,0.0)
	_graph.position.x=_graph_x

## --- Actions ------------------------------------------------------------------

func _select(id: String) -> Dictionary:
	if id==selected:return {"ok":true,"same":true}
	selected=id
	_graph_x=0.0
	return _restage()

## A slot opens its original info popup or resumes its pending card choice.
func _slot_pressed(id: String) -> Dictionary:
	if _dragged():return {"ok":true,"ignored_after_drag":true}
	var runtime: Object=_runtime()
	var pending: Dictionary=runtime.state.get("pending",{})
	if not pending.is_empty():
		if str(pending.get("node",""))==id:return _find(selected)
		_message("진행 중인 수호성 카드 선택을 먼저 완료하세요.")
		return _fail("source_guardian_window_card_pending")
	if not _rows_available():
		_message("원본 수호성 정보를 표시할 수 없습니다.")
		return _fail("source_guardian_window_info_unavailable")
	info=id
	return _restage()

func _close_info() -> Dictionary:
	info=""
	return _restage()

## A tab, a slot popup or a finished action on the open window: the same
## window as a full build of the new state, by updating the mounted one.
## Changed texts / visibility / states are set in place, the popup is
## shown or hidden, the lists are refilled and the star's graph is reused
## or rebuilt (_fill). Anything else (another binding kind changed, a node
## that cannot be updated) builds the whole window as before.
func _restage() -> Dictionary:
	var started: int=FRAME_HITCH.now()
	var trees: Variant=_stage_trees
	_stage_trees=_window_trees()
	var result: Dictionary=_restage_in_place()
	_stage_trees=trees
	if result.is_empty():result=_stage()
	FRAME_HITCH.detail("growth.guardian_restage",started)
	return result

var _restaging: bool=false
var _scroll_extent: Vector2=Vector2.ZERO
var _extent_root: int=0
func _graph_content() -> Node:
	var located: Dictionary=_locate(_scene,_out,"ScrollView_SkillTree") if is_open() else {}
	var scroll: Variant=located.player.source_nodes.get(located.offset) if located.get("ok",false) else null
	return (scroll as Node).find_child("SourceOriginalScrollContent",true,false) if is_instance_valid(scroll) else null

func _restage_in_place() -> Dictionary:
	_restaging=true
	var result: Dictionary=_restage_mounted()
	_restaging=false
	return result

func _restage_mounted() -> Dictionary:
	if not is_open() or _shown_spec.is_empty() or not last_result.get("ok",false) or not last_result.get("handled",false):return {}
	var updated: Dictionary=_spec()
	if not _compatible_specs(_shown_spec,updated):return {}
	if bool(updated.get(POPUP,{}).get("visible",false)) and not bind_lazy_project(_scene,_out,POPUP,updated):return {}
	if not _apply_changed_bindings(_scene,_out,_shown_spec,updated):return {}
	var kept: Dictionary={}
	for key: String in _scrolls:kept[key]=float(_scrolls[key].get("value",0.0))
	var previous: Node2D=_graph
	var filled: Dictionary=_fill(_scene,_out)
	if not filled.get("ok",false):return {}
	# The replaced graph of this star (other stars stay cached).
	if is_instance_valid(previous) and previous!=_graph and not _graph_cache.values().any(func(entry: Dictionary) -> bool:return entry.graph==previous):
		previous.hide()
		previous.queue_free()
	for key: String in _scrolls:
		if kept.has(key):_scroll_to(key,kept[key])
	last_result={"ok":true,"handled":true,"member":ROOT,"filled":filled}
	return last_result

## Two specs of this window that the mounted one can move between: the
## same entries with the same unbound values (callables with their
## arguments), except the slot popup's own entries, which are bound once
## when the popup is first shown and only carry fixed callables.
func _compatible_specs(before: Dictionary, after: Dictionary) -> bool:
	var common_before: Dictionary={}
	var common_after: Dictionary={}
	for key: String in after:
		if before.has(key):
			common_before[key]=before[key]
			common_after[key]=after[key]
		elif not _popup_keys.has(key):return false
	for key: String in before:
		if not after.has(key) and not _popup_keys.has(key):return false
	return _same_unbound(common_before,common_after)

## 활성화: quote -> confirmation -> execute. An opened passive skill can
## enter the authored 강화 screen when the selected pack provides it.
func _info_ok() -> Dictionary:
	var runtime: Object=_runtime()
	var id: String=info
	if id.is_empty():return _fail("source_guardian_window_slot_unselected")
	if (runtime.state.get("nodes",[]) as Array).has(id):
		var row: Dictionary=runtime.node(id)
		if row.get("kind","")=="active":return _cast(id)
		if int(row.get("max_level",0))<=runtime.guardian_level(id):return _close_info()
		return _open_guardian_step("guardian_enchant",[selected,id],"수호성 강화")
	if str((runtime.state.get("pending",{}) as Dictionary).get("node",""))==id:
		info=""
		return _find(selected)
	var offer: Dictionary=runtime.quote("activate",id)
	if not offer.get("ok",false):
		_message(str(offer.get("message","활성화할 수 없습니다")))
		return {"ok":false}
	var owner: Object=hud()
	if owner==null or not owner.has_method("confirm_action"):return _fail("source_guardian_window_confirmation_unavailable")
	var group: String=selected
	var confirm: String="confirm_source_action" if owner.has_method("confirm_source_action") else "confirm_action"
	owner.call(confirm,"수호성 활성화",str(offer.message),"확인",func(_count: int) -> void:
		var response: Dictionary=runtime.execute("activate",id,1,int(offer.get("revision",0)),int(offer.get("day",-1)))
		_message(str(response.get("message","")))
		info=""
		if response.get("ok",false) and not (runtime.state.get("pending",{}) as Dictionary).is_empty():_find(group)
		elif is_open():_restage())
	return {"ok":true,"quoted":"activate"}

func _find(group: String) -> Dictionary:
	return _open_guardian_step("guardian_find",[group],"수호성 찾기")

func _open_guardian_step(key: String, arguments: Array, title: String) -> Dictionary:
	var owner: Object=hud()
	var controller: Variant=owner.get("original_main_ui_controller") if owner!=null else null
	if is_instance_valid(controller) and controller.has_method("try_open_feature_window"):
		var opened: Dictionary=controller.try_open_feature_window(key,arguments)
		if opened.get("handled",false):return opened
	_message("원본 %s 화면을 열 수 없습니다." % title)
	return _fail("source_%s_window_unavailable" % key)

func _cast(id: String) -> Dictionary:
	var runtime: Object=_runtime()
	var offer: Dictionary=runtime.quote("guardian_cast",id)
	if not offer.get("ok",false):
		_message(str(offer.get("message","사용 스킬을 시전할 수 없습니다")))
		return _fail("source_guardian_cast_refused")
	var owner: Object=hud()
	if owner==null or not owner.has_method("confirm_source_action"):return _fail("source_guardian_window_confirmation_unavailable")
	var accept:=func(_count: int) -> void:
		var response: Dictionary=runtime.execute("guardian_cast",id,1,int(offer.get("revision",0)),int(offer.get("day",-1)))
		_message(str(response.get("message","")))
		if is_open():_restage()
	var review: Variant=owner.call("confirm_source_action","수호성 스킬 시전",str(offer.message),"시전",accept)
	return {"ok":true,"quoted":"guardian_cast"} if is_instance_valid(review) else _fail("source_guardian_window_confirmation_unavailable")

## 수호성 마법발동 스킬 설정 ON: the existing representative action.
func _represent() -> Dictionary:
	var runtime: Object=_runtime()
	var id: String=info
	var offer: Dictionary=runtime.quote("representative",id)
	if not offer.get("ok",false):
		_message(str(offer.get("message","지정할 수 없습니다")))
		return {"ok":false}
	var owner: Object=hud()
	if owner==null or not owner.has_method("confirm_action"):return _fail("source_guardian_window_confirmation_unavailable")
	var confirm: String="confirm_source_action" if owner.has_method("confirm_source_action") else "confirm_action"
	owner.call(confirm,"분류 발동 스킬 지정",str(offer.message),"확인",func(_count: int) -> void:
		var response: Dictionary=runtime.execute("representative",id,1,int(offer.get("revision",0)),int(offer.get("day",-1)))
		_message(str(response.get("message","")))
		if is_open():_restage())
	return {"ok":true,"quoted":"representative"}

func _reset() -> Dictionary:
	var runtime: Object=_runtime()
	var offer: Dictionary=runtime.quote("guardian_reset",selected)
	if not offer.get("ok",false):
		_message(str(offer.get("message","초기화할 수 없습니다")))
		return {"ok":false}
	var owner: Object=hud()
	if owner==null or not owner.has_method("confirm_action"):return _fail("source_guardian_window_confirmation_unavailable")
	var target: String=selected
	var confirm: String="confirm_source_action" if owner.has_method("confirm_source_action") else "confirm_action"
	owner.call(confirm,"수호성 초기화",str(offer.message),"확인",func(_count: int) -> void:
		var response: Dictionary=runtime.execute("guardian_reset",target,1,int(offer.get("revision",0)),int(offer.get("day",-1)))
		_message(str(response.get("message","")))
		if is_open():_restage())
	return {"ok":true,"quoted":"guardian_reset"}
