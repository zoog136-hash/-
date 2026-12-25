extends SceneTree
## The original 523 수호성 window (source_main_guardian_window.gd) over the
## existing world.growth guardians. Without arguments (no original files): the
## six stars match the growth guardians, the layout measured on the original
## help picture is in one data file, slot cells follow SkillTreeSlot UIPosX/Y,
## The original popup runs each quoted action after confirmation and keeps
## unavailable source steps inside the current window.
## Real input: -- --pack=<private original main UI pack directory>: the graph
## mounts with every slot and prerequisite line, the opened-slot effect list
## and the slot info popup.
const WINDOW=preload("res://scripts/ui/original_ui/source_main_guardian_window.gd")
const PARTS=preload("res://scripts/ui/original_ui/source_main_guardian_parts.gd")
const SOURCE_PACK=preload("res://scripts/ui/original_ui/source_pack.gd")
var checks: int=0
var failures: Array[String]=[]

class FakeSource extends RefCounted:
	func constant(_name: String) -> float:
		return 1200.0
	func has_node(_id: String) -> bool:
		return true
	var data: Dictionary={}
	var nodes: Dictionary={}
	func rewards(id: String, level: int) -> Array:
		return nodes[id].rewards.filter(func(reward: Dictionary) -> bool: return int(reward.row.Level)==level)

class FakeGrowth extends RefCounted:
	var config: Dictionary={}
	var state: Dictionary={"nodes":[],"pending":{},"guardian_representatives":{}}
	var guardian_source=FakeSource.new()
	var world: Object
	var executed: Array=[]
	func _init() -> void:
		var parsed: Variant=JSON.parse_string(FileAccess.get_file_as_string("res://data/growth/guardian_source523.json"))
		config={"guardians":parsed.get("guardians",[])}
		guardian_source.data=parsed
		for group: Dictionary in config.guardians:
			for row: Dictionary in group.nodes:guardian_source.nodes[str(row.id)]=row
	var levels: Dictionary={}
	func guardian_level(id: String) -> int:
		return int(levels.get(id,0))
	func guardian_representative(category: int) -> String:
		return str(state.guardian_representatives.get(str(category),""))
	func node(id: String) -> Dictionary:
		for group: Dictionary in config.guardians:
			for row: Dictionary in group.nodes:
				if str(row.id)==id:return row
		return {}
	func quote(action: String, id: String="", _count: int=1) -> Dictionary:
		return {"ok":true,"message":"%s %s" % [action,id],"revision":3}
	func execute(action: String, id: String, count: int, revision: int, day: int=-1) -> Dictionary:
		executed.append([action,id,count,revision,day])
		return {"ok":true,"message":"done"}

class FakeWorld extends Node:
	var growth: RefCounted
	var inventory: Dictionary={"수호석":12}

class FakeHud extends Node:
	var messages: Array[String]=[]
	var original_main_ui_controller: Node
	var review: Control
	var accept: Callable
	var review_available: bool=true
	func show_message(text: String) -> void:
		messages.append(text)
	func confirm_action(_title: String, _body: String, _action: String, _callback: Callable, _maximum: int=0) -> Control:
		return null
	func confirm_source_action(_title: String, _body: String, _action: String, callback: Callable) -> Control:
		if not review_available:return null
		accept=callback
		review=Control.new()
		add_child(review)
		return review
	func accept_review() -> void:
		if not is_instance_valid(review):return
		review.free()
		var callback: Callable=accept
		accept=Callable()
		if callback.is_valid():callback.call(1)

func check(ok: bool, label: String) -> void:
	checks+=1
	if not ok:failures.append(label)

func _initialize() -> void:
	_run.call_deferred()

## The original's own words of a slot (help pictures 1, 2 and 5).
func _texts(window: RefCounted, growth: FakeGrowth) -> void:
	var skill: String="source523_2052"
	check(PARTS.title(growth,skill)=="발동:파이어 붐" and PARTS.title(growth,"source523_2112",2)=="발동:아이스 스트라이크 [Lv.2]" and PARTS.title(growth,"source523_2931")=="사용:리젠 바디" and PARTS.title(growth,"source523_2042")=="능력치","slot titles as in the help pictures")
	var rows: Array=PARTS.info_rows(growth,skill,0)
	check(rows.any(func(row: Array) -> bool:return row[0]=="효과" and row[1]=="발동 확률 4%" and row[2]==PARTS.ODDS_COLOR) and rows.any(func(row: Array) -> bool:return row[0]=="지속시간" and row[1]=="순간"),"파이어 붐: 발동 확률 4%, 순간: "+str(rows))
	check(PARTS.info_rows(growth,"source523_2232",0).any(func(row: Array) -> bool:return row[0]=="지속시간" and row[1]=="30초"),"a debuff skill names its seconds")
	check(PARTS.effect_lines(growth,"source523_2042",0)==["근거리 대미지 +1","원거리 대미지 +1","마법 대미지 +1"] and PARTS.effect_lines(growth,"source523_2792",0)==["발동:리커버리 웨이트"],"one line per effect, a doubled reward once")
	growth.state.nodes=["source523_2022","source523_2032"]
	var list: Array=window._effect_rows(growth,growth.config.guardians[0])
	check(list.slice(0,4)==[["발동:어스 붐","",true],["근거리 명중 +1","",true],["원거리 명중 +1","",true],["근거리 대미지 +1","",false]] and list.size()>29,"the list holds every slot, the closed ones dimmed: "+str(list.slice(0,4)))
	growth.state["searches"]={"source523_2042":{"failed":[1,3]},"source523_2022":{"failed":[0]}}
	check(WINDOW._tried(growth,growth.config.guardians[0].nodes,{"source523_2022":true})=={"source523_2042":"2/%d" % int(growth.node("source523_2042").cards)},"failed cards of a closed slot are counted, an opened slot shows none")
	growth.state.erase("searches")
	growth.state.nodes=[]
	for group: Dictionary in growth.config.guardians:
		check((group.nodes as Array).filter(WINDOW._nudged).size()==1,"one slot per star is pointed at: "+str(group.id))
	# The constants are the client's current text table.
	if not PARTS.Tables.not_installed():
		var table: Dictionary={}
		for row: Dictionary in PARTS.Tables.rows("UIStaticTextData_Korean"):
			if str(row.get("TextDesc","")).begins_with("SKILLTREE_"):table[str(row.TextDesc)]=str(row.get("Text","")).replace("\r","")
		var same: bool=table.get("SKILLTREE_ALL\\LABEL_GUIDE")==PARTS.GUIDE and table.get("SKILLTREE_ALL\\ND_BUTTON\\LABEL_TIP")==PARTS.RESET_TIP
		for path: String in PARTS.HELP_TEXTS:same=same and table.get("SKILLTREE_TOOLTIP\\"+path.to_upper().replace("/","\\"))==PARTS.HELP_TEXTS[path]
		check(same,"the fixed captions equal UIStaticTextData_Korean")
		var differing: Array=[]
		for id: String in growth.guardian_source.nodes:
			for reward: Dictionary in growth.guardian_source.nodes[id].rewards if growth.guardian_source.nodes[id].kind=="stat" else []:
				var original: Dictionary=preload("res://scripts/ui/original_ui/source_item_option_rows.gd").line_of(PARTS.Tables.row("Bonus",int(reward.bonus.ID)))
				# 연사 무기 (application type 221) has no line in that reader.
				if original.is_empty() and str(reward.bonus_type.Name)=="DamageReductionForSpellAttackWeapon":continue
				if PARTS._bonus_line(reward)!="%s %s" % [original.get("name",""),original.get("value","")]:differing.append([id,PARTS._bonus_line(reward),original])
		check(differing.is_empty(),"every bonus line equals the original tooltip's: "+str(differing.slice(0,6)))
		var icons: Array=PARTS.ICON_ASSETS.keys()
		var said: Array=(PARTS as Script).get_script_constant_map().values().filter(func(entry: Variant) -> bool:return entry is Array and entry.size()==3 and entry[0] is String and entry[0]==PARTS.TEXT)
		var unlike: Array=said.filter(func(entry: Array) -> bool:return str(PARTS.Tables.row(entry[0],entry[1]).get("Description","")).replace("\\n","\n").replace("\r","").strip_edges()!=str(entry[2]))
		check(said.size()>=16 and unlike.is_empty(),"every sentence equals the text table: "+str(unlike))
		check(icons.all(func(id: int) -> bool:return int(PARTS.Tables.row("Icon",id).get("AssetID",0))==PARTS.ICON_ASSETS[id]),"the slot icons equal the Icon table")
		check(PARTS.ALIGNMENTS.keys().all(func(id: int) -> bool:return not str(PARTS.Tables.row("DescData_Korean",PARTS.ALIGNMENTS[id]).get("Description","")).is_empty()),"each alignment has its word")

func _host() -> Dictionary:
	var world:=FakeWorld.new()
	var growth:=FakeGrowth.new()
	growth.world=world
	world.growth=growth
	var hud:=FakeHud.new()
	world.add_child(hud)
	root.add_child(world)
	return {"world":world,"hud":hud,"growth":growth}

func _run() -> void:
	var host: Dictionary=_host()
	var growth: FakeGrowth=host.growth
	var ids: Array=growth.config.guardians.map(func(g: Dictionary) -> String: return str(g.id))
	check(ids.size()==6 and ids.all(func(id: String) -> bool: return WINDOW.STARS.has(id)),"the six original stars match the growth guardians: "+str(ids))
	var values: Dictionary=WINDOW.layout()
	check(str(values.get("status",""))=="원본 도움말 그림에서 잼" and float(values.get("column_pitch",0))==86.0 and float(values.get("row_pitch",0))==86.0,"the cell pitch is the one measured on the original help picture")
	check(WINDOW.cell_centre(values,1,1)==Vector2(64.0,430.0-43.0) and WINDOW.cell_centre(values,2,2)-WINDOW.cell_centre(values,1,1)==Vector2(float(values.column_pitch),-float(values.row_pitch)),"cells follow UIPosX right and UIPosY down")
	var window=WINDOW.new()
	window._hud=weakref(host.hud)
	window.selected="joe"
	var reset: Dictionary=window._reset()
	check(growth.executed.is_empty(),"초기화 waits for the confirmation")
	host.hud.accept_review()
	check(reset.get("ok",false) and growth.executed==[["guardian_reset","joe",1,3,-1]],"초기화 confirms and executes the existing guardian_reset: "+str(growth.executed))
	check(window._slot_pressed("source523_2022").get("code")=="source_guardian_window_info_unavailable" and not host.hud.messages.is_empty(),"a missing slot-info scene keeps the action pending without a substitute")
	# The slot info popup's actions and lines (existing guardian runtime).
	var slot: Dictionary=growth.config.guardians[0].nodes[1]
	window.info=str(slot.id)
	var activated: Dictionary=window._info_ok()
	check(activated.get("ok",false) and growth.executed[-1]==["activate",str(slot.id),1,3,-1] and not host.hud.accept.is_valid(),"활성화 pays nothing, so it goes to the cards without a question: "+str(growth.executed))
	window.info=str(slot.id)
	var represented: Dictionary=window._represent()
	host.hud.accept_review()
	check(represented.get("ok",false) and growth.executed[-1]==["representative",str(slot.id),1,3,-1],"ON executes the existing representative action")
	var info_rows: Array=window._info_rows(growth,str(slot.id))
	var lines: Array=info_rows.map(func(row: Dictionary) -> String: return str(row.spec["Nd_Bonus/Text_Bonus"].text))
	check(lines==["근거리 명중 +1","원거리 명중 +1"] and info_rows.all(func(row: Dictionary) -> bool: return row.member==WINDOW.INFO_ROW),"an ability slot lists each bonus of the guardian source on its own line: "+str(lines))
	_texts(window,growth)
	var opened: Dictionary={}
	var active: Dictionary={}
	for group: Dictionary in growth.config.guardians:
		for row: Dictionary in group.nodes:
			if row.kind=="active" and int(row.get("max_level",0))==0:active=row
			elif int(row.get("max_level",0))>1:opened=row
	check(not opened.is_empty() and not active.is_empty(),"the source models have an upgradable slot and an active skill")
	if not opened.is_empty():
		growth.state.nodes=[str(opened.id)]
		window.info=str(opened.id)
		check(window._info_ok().get("code")=="source_guardian_enchant_window_unavailable" and window.info==opened.id,"a missing upgrade keeps the original info and selection")
	if not active.is_empty():
		growth.state.nodes=[str(active.id)]
		window.info=str(active.id)
		var before: int=growth.executed.size()
		host.hud.review_available=false
		check(not window._info_ok().get("ok",false) and growth.executed.size()==before,"a missing cast confirmation leaves the runtime untouched")
		host.hud.review_available=true
		check(window._info_ok().get("quoted")=="guardian_cast" and growth.executed.size()==before,"the authored skill action opens its confirmation")
		host.hud.accept_review()
		check(growth.executed.size()==before+1 and growth.executed[-1]==["guardian_cast",str(active.id),1,3,-1],"confirming executes the existing guardian cast once")
	# 토탈 리젠 is a 사용 skill with stages: 강화 first, the cast at the last one.
	var staged: Dictionary=growth.node("source523_3001")
	check(staged.get("kind")=="active" and WINDOW._next_step(growth,staged,true)=="enchant","a 사용 skill with a next stage can be 강화 from its popup")
	growth.levels["source523_3001"]=3
	check(WINDOW._next_step(growth,staged,true)=="cast" and WINDOW._next_step(growth,slot,true).is_empty() and WINDOW._next_step(growth,slot,false)=="activate","the last stage casts; an opened ability slot has nothing left")
	growth.levels.clear()
	growth.state.nodes=[]
	growth.state.pending={"node":str(slot.id),"cards":3}
	check(window._slot_pressed("another").get("code")=="source_guardian_window_card_pending","another slot does not discard a pending selection")
	check(window._slot_pressed(str(slot.id)).get("code")=="source_guardian_find_window_unavailable" and growth.state.pending.node==slot.id,"a missing card scene preserves the exact pending selection")
	var renewal: String=FileAccess.get_file_as_string("res://scripts/ui/renewal_hud.gd")
	check(renewal.contains("_open_original_feature(\"guardians\")") and not renewal.contains("func open_growth_native"),"수호성 opens the original window first, a pending card choice stays native")
	var pack_dir: String=""
	for value: String in OS.get_cmdline_user_args():
		if value.begins_with("--pack="):pack_dir=value.trim_prefix("--pack=")
	if not pack_dir.is_empty():await _real_pack(pack_dir)
	host.world.queue_free()
	print("ORIGINAL_UI_GUARDIAN_WINDOW_RESULT ",JSON.stringify({"checks":checks,"failures":failures,"real_input_checked":not pack_dir.is_empty()}))
	quit(0 if failures.is_empty() else 1)

func _shows(node: Node, text: String) -> bool:
	if node.has_meta("source_text") and str(node.get_meta("source_text").original_options.text)==text:return true
	return node.get_children().any(_shows.bind(text))

## Entering shows the window first; pictures and effects follow in a few
## frames, or at once when something is pressed before.
func _enters(window: RefCounted, growth: FakeGrowth, parent: Node) -> void:
	var star: String=str(growth.config.guardians[0].id)
	var skills: int=(growth.config.guardians[0].nodes as Array).filter(func(row: Dictionary) -> bool:return str(row.kind)!="stat").size()
	for pressed: bool in [false,true]:
		window.close()
		window._expire_graph(window._graph_lease)
		window.open(parent,star)
		check(window._late_icons.size()==skills and window._late_effects and not window._scrolls.has(window._effect_key),"pictures and effects are left for the next frames")
		if pressed:window._slot_pressed(str(growth.config.guardians[0].nodes[0].id))
		else:
			for frame: int in 90:
				if window._late_effects:await process_frame
		check(window._late_icons.is_empty() and not window._late_effects and (window._scrolls[window._effect_key].mounted as Dictionary).size()>8,"then all of them are there"+(" as soon as a slot is pressed" if pressed else ""))
	window._close_info()

## Help pictures 1 and 5: opened slots lit and still, closed ones dark and
## still, one pointed at; the symbol; an effect list that keeps its rows.
func _look(window: RefCounted, growth: FakeGrowth, first: Dictionary) -> void:
	var clips: Dictionary={}
	for slot: Node in window._graph.get_children():
		var clip: String=str(slot.get_meta(WINDOW.GRAPH_CLIP_META,""))
		if not clip.is_empty():clips[clip]=int(clips.get(clip,0))+1
	check(clips=={"Fx_Represent_Off":1,"Fx_None":(growth.config.guardians[0].nodes as Array).size()-1},"one lit slot, the others dark, none glowing: "+str(clips))
	var symbol: Dictionary=window._locate(window._scene,window._out,"Nd_SkillTreeInfo/Sp_Symbol")
	var face: Sprite2D=symbol.player.source_nodes[symbol.offset].get_node_or_null("GuardianSymbol")
	check(face!=null and face.visible and face.texture.get_size()==Vector2(196,149),"SkillTree_Symbol_Zoewoo stands beside the graph")
	var view: Dictionary=window._scrolls[window._effect_key]
	var mounted: Dictionary=(view.mounted as Dictionary).duplicate()
	var top: Node2D=mounted[0]
	var kept: Node2D=mounted[8]
	var offset: int=top.get_meta(WINDOW.EFFECT_NODES_META)[0]
	check(mounted.size()<=19 and mounted.size()<(view.rows as Array).size() and str(top.source_nodes[offset].get_meta("source_text").original_options.text)=="발동:어스 붐","only the visible effect lines are mounted")
	window._scroll_to(window._effect_key,-90.0)
	window._select(str(growth.config.guardians[1].id))
	view=window._scrolls[window._effect_key]
	top=view.mounted[0]
	check(view.value==0.0 and view.mounted[8]==kept and str(top.source_nodes[offset].get_meta("source_text").original_options.text)=="발동:디크리즈 어택" and face.texture.get_size()!=Vector2(196,149),"another star renews words and symbol on the same nodes, from the top")
	window._select(str(growth.config.guardians[0].id))
	growth.state.nodes=[]
	growth.state["searches"]={str(first.id):{"failed":[1]}}
	window._restage()
	var pointed: Array=window._graph.get_children().filter(func(slot: Node) -> bool:return slot.get_meta(WINDOW.GRAPH_CLIP_META,"")=="Fx_Slot_Off")
	check(pointed.size()==1 and window._graph_inputs[3]=={str(first.id):"1/3"},"the closed first slot is pointed at and counts its failed card")
	growth.state.erase("searches")
	growth.state.nodes=[str(first.id)]
	window._restage()

func _real_pack(pack_dir: String) -> void:
	var receipt: Variant=JSON.parse_string(FileAccess.get_file_as_string(pack_dir.path_join("receipt.json")))
	check(receipt is Dictionary,"pack receipt readable")
	if not receipt is Dictionary:return
	var pack=SOURCE_PACK.new()
	var loaded: Dictionary=pack.open(pack_dir,str(receipt.manifest_sha256))
	check(loaded.get("ok",false),"pack opens: "+str(loaded))
	if not loaded.get("ok",false):return
	var host: Dictionary=_host()
	var growth: FakeGrowth=host.growth
	var first: Dictionary=growth.config.guardians[0].nodes[0]
	growth.state.nodes=[str(first.id)]
	var parent:=Node2D.new()
	root.add_child(parent)
	var window=WINDOW.new()
	check(window.configure(pack,host.hud).get("ok",false),"window configures")
	for group: Dictionary in growth.config.guardians:
		var lines: int=0
		for node: Dictionary in group.nodes:lines+=(node.get("prerequisites",[]) as Array).size()
		var opened: Dictionary=window.open(parent,str(group.id)) if group==growth.config.guardians[0] else window._select(str(group.id))
		var filled: Dictionary=opened.get("filled",{})
		check(opened.get("handled",false) and int(filled.get("slots",0))==(group.nodes as Array).size() and int(filled.get("lines",-1))==lines,"star graph mounts: %s %s" % [str(group.id),str(opened).left(400)])
	window._select(str(growth.config.guardians[0].id))
	await _enters(window,growth,parent)
	check(int(window.last_result.filled.get("effects",-1))==1,"the opened slot is listed in the effect list: "+str(window.last_result.filled))
	_look(window,growth,first)
	var graph: Node2D=window._graph
	window._graph_x=maxf(window._graph_min,-80.0)
	graph.position.x=window._graph_x
	var scroll_x: float=graph.position.x
	var shown: Dictionary=window._slot_pressed(str(first.id))
	check(shown.get("handled",false) and str(shown.filled.get("info",""))==str(first.id),"a slot opens the original info popup: "+str(shown).left(300))
	check(window._graph==graph and graph.position.x==scroll_x,"the popup reuses all mounted slots and keeps horizontal scroll")
	check(window._shown_spec["Nd_SkillInfo/Btn_Ok"].displaystate==false and window._shown_spec["Btn_Ok/Disabled/Label"].text=="활성화","an opened slot with nothing left keeps a dead 활성화")
	check(window._close_info().get("handled",false) and window.info.is_empty(),"닫기 closes the popup")
	check(window._graph==graph,"closing the popup leaves the original graph in place")
	window.close()
	check(not window.is_open() and not graph.visible and graph.process_mode==Node.PROCESS_MODE_DISABLED,
		"the recently closed graph takes no input and runs no animations")
	var lease: int=window._graph_lease
	check(window.open(parent,str(growth.config.guardians[0].id)).get("handled",false) and window._graph==graph
		and graph.visible and graph.position.x==0.0,"a quick reopen mounts the same unchanged graph from its initial scroll")
	window._expire_graph(lease)
	check(window._graph==graph and not graph.is_queued_for_deletion(),"the old expiry cannot remove a reattached graph")
	window.close()
	var tried: String=str(growth.config.guardians[0].nodes[1].id)
	growth.state["searches"]={tried:{"failed":[0,2]}}
	check(window.open(parent,str(growth.config.guardians[0].id)).get("handled",false) and window._graph==graph and graph.visible
		and window._graph_inputs[3].has(tried) and graph.get_children().any(func(slot: Node) -> bool:return slot.has_meta(WINDOW.GRAPH_ITEM_META) and _shows(slot,"2/%d" % int(growth.config.guardians[0].nodes[1].cards))),
		"after a failed card only that slot of the kept graph is renewed")
	growth.state.erase("searches")
	window.close()
	growth.state.nodes.append(tried)
	check(window.open(parent,str(growth.config.guardians[0].id)).filled.effects==2 and window._graph!=graph,
		"ownership changed during the close builds the graph with both open slots")
	window.close()
	window._expire_graph(window._graph_lease)
	check(window._graph==null,"expiry frees the graph parked after close")
	await process_frame
	parent.queue_free()
	host.world.queue_free()
