extends SceneTree
## 다중 강화 on the original Enchant_All / Enchant_Inventory (user report
## 2026-12-22: the 일괄 선택 window over the bag list, a black centre slot,
## overlapping bottom texts).
## Always: the one-roll-at-a-time series over a fake world (stop reasons, 중지,
## the failure policy switch, one save-carrying roll per step).
## With the pack (--source523-pack), actual Main at 2000x897 with 20 +2 rings
## and 883 original 장신구 마법 주문서 (각인) #226992:
##  - no two window texts overlap: single, multi, AUTO, 일괄 선택;
##  - 다중 has its one slot (the 주문서, drawn) and lists the picked items;
##  - 일괄 선택 takes the list's place; 등급 row stays off as authored;
##  - ConstantData 53162 items at most; too few scrolls / Adena are refused;
##  - rolls are made one by one; after every roll the file on disk already
##    holds that roll's scroll, fee and item level; 강화 중지 and closing the
##    window keep the rolls made and roll nothing more.
##   TWILIGHT_ENCHANT_SHOT=<dir> also writes pictures (needs a display).
const WINDOW=preload("res://scripts/ui/original_ui/source_main_enchant_window.gd")
const NamedTree=preload("res://scripts/ui/original_ui/source_main_named_tree.gd")
const METRICS=preload("res://scripts/ui/original_ui/source_font_metrics.gd")
const PRESENCE=preload("res://tests/pack_presence.gd")
const DEF=preload("res://scripts/resources/current523_definition_rows.gd")
const QA=preload("res://tests/qa_class_selection.gd")
const SUPPLY=preload("res://scripts/loot/patch523_item_inventory.gd")
const STACK=preload("res://scripts/loot/current523_native_stack.gd")
const SERIES="res://scripts/enhancement_series.gd"
const RING: int=656
const SCROLL: int=226992
const RINGS: int=20
const SCROLLS: int=883
const INVEN="Enchant_Inventory_Layout/Nd_Inven/"
var checks: int=0
var failures: Array[String]=[]
var evidence: Dictionary={}
var pack_ran: bool=false
var world: Node
var window: RefCounted
var scroll: String=""
var lucky: int=1

class FakeHud extends Node:
	var messages: Array[String]=[]
	var opened: Array=[]
	func show_message(text: String) -> void:messages.append(text)
	func append_log(_text: String) -> void:pass
	func open_enhancement(name: String, rows: Array) -> void:opened.append([name,rows])

class FakeWorld extends Node:
	var hud:=FakeHud.new()
	var item_instances: Dictionary={"a":{"level":0},"b":{"level":0},"c":{"level":0}}
	var inventory: Dictionary={"s":20}
	var enhancement_failures: int=0
	var enhancement_series_quiet: bool=false
	var enhancement_series_last: Dictionary={}
	var results: Array[String]=[]
	func _enhancement_stock(_n: String, _c: int) -> Dictionary:return {}
	func _scroll_kind(_n: String, _r: Dictionary={}) -> String:return "armor"
	func _scroll_mode(_n: String) -> String:return "normal"
	func _parse_enhancement_target(raw: String) -> Dictionary:return {"id":raw,"name":raw}
	func _item_instance_level(id: String, _n: String) -> int:return int(item_instances[id].level)
	func _enhancement_candidates(_k: String, _m: String, _n: String) -> Array:return item_instances.keys()
	func _enhancement_powder_text(amount: int) -> String:return str(amount)
	func _request_general_save() -> void:pass
	func _attempt_enhancement(_n: String, id: String) -> void:
		var result: String=results.pop_front() if not results.is_empty() else "success"
		var from: int=int(item_instances[id].level)
		inventory.s-=1
		if result=="success":item_instances[id].level=from+1
		elif result=="destroy":item_instances.erase(id)
		enhancement_series_last={"result":result,"from":from,"to":from+1 if result=="success" else from}

func _initialize() -> void:run.call_deferred()

func check(ok: bool, label: String) -> bool:
	checks+=1
	if not ok:
		failures.append(label)
		printerr("ENCHANT_MULTI_SCREEN_FAIL: ",label)
	return ok

func frames(count: int=4) -> void:
	for i: int in count:await process_frame

func run() -> void:
	if check(ResourceLoader.exists(SERIES),"the one-roll-at-a-time series is there"):series()
	if PRESENCE.definitions() and not OS.get_environment("TWILIGHT_SOURCE_UI").is_empty():await original()
	print("ENCHANT_MULTI_SCREEN_RESULT ",JSON.stringify(PRESENCE.partial({"checks":checks,"failures":failures,"evidence":evidence},pack_ran,"original 다중 강화 screen on actual Main")))
	quit(0 if failures.is_empty() else 1)

## --- The series over a fake world ---------------------------------------------

func _fake(results: Array[String], goal: int, auto: bool=false) -> Array:
	var fake:=FakeWorld.new()
	fake.add_child(fake.hud)
	fake.results=results
	root.add_child(fake)
	return [fake,load(SERIES).new(fake,"s",["a","b","c"],goal,auto)]

func series() -> void:
	var pair: Array=_fake([],2)
	var fake: FakeWorld=pair[0]
	var run_: RefCounted=pair[1]
	check(run_.step() and fake.inventory.s==19 and int(fake.item_instances.a.level)==1 and not fake.enhancement_series_quiet,"a step is one roll; the single roll presents again between steps")
	run_.step();run_.step()
	var stopped: Dictionary=run_.finish(run_.CANCELLED)
	check(fake.inventory.s==17 and int(stopped.rolls)==3 and stopped.stop=="cancel" and int(fake.item_instances.a.level)==2 and int(fake.item_instances.b.level)==1,"중지 keeps the three rolls made: "+str(stopped))
	check(not run_.step() and fake.inventory.s==17,"no roll after 중지")
	check(fake.hud.opened.size()==1,"the target list is refreshed once at the end")
	fake.free()
	pair=_fake(["success","maintain"],1)
	while pair[1].step():pass
	var failed: Dictionary=pair[1].finish()
	check(failed.stop=="fail" and int(failed.rolls)==2 and int(pair[0].item_instances.c.level)==0,"today's rule: the first failure ends the series: "+str(failed))
	pair[0].free()
	pair=_fake(["success","destroy"],1)
	pair[1].continue_after_failure=true
	while pair[1].step():pass
	var went_on: Dictionary=pair[1].finish()
	check(went_on.stop=="" and int(went_on.rolls)==3 and int(went_on.reached)==2 and int(went_on.failed)==1 and int(pair[0].item_instances.c.level)==1,"the policy switch goes on with the remaining items: "+str(went_on))
	pair[0].free()
	pair=_fake([],9)
	pair[0].inventory.s=2
	while pair[1].step():pass
	check(pair[1].finish().stop=="scroll" and pair[0].inventory.s==0,"the scroll running out ends it")
	check(pair[0].hud.opened[0][1].is_empty(),"a used-up scroll lists no target")
	pair[0].free()
	pair=_fake(["maintain","decrease","success"],1,true)
	while pair[1].step():pass
	check(pair[1].finish().stop=="" and pair[0].inventory.s==15,"자동 강화 rolls a failed item again")
	pair[0].free()

## --- Original screen ----------------------------------------------------------

func original() -> void:
	root.size=Vector2i(2000,897)
	world=load("res://Main.tscn").instantiate()
	root.add_child(world)
	current_scene=world
	check(QA.enter_game(world),"Main class selection")
	await QA.wait_for_aden_source(self,world)
	world.save_timer=-100000
	world.player.set_physics_process(false)
	world.gold=10500450
	if not check(SUPPLY.commit(world,[{"item_class_id":RING,"amount":RINGS,"bless_raw":1,"enchant":2},{"item_class_id":SCROLL,"amount":SCROLLS,"bless_raw":1,"enchant":0}],
			{"kind":"qa_multi_enchant_screen"}),"supply 20 original rings and 883 original scrolls"):return
	for uid: String in world.item_instances:
		var proof: Dictionary=STACK.proof(world,uid)
		if int(proof.get("record",{}).get("source_item_class_id",0))==SCROLL:scroll=str(proof.record.name)
	if not check(not scroll.is_empty(),"the original scroll stack"):return
	open()
	await frames(20)
	window=world.hud.original_main_ui_controller.enchant_window()
	if not check(window!=null and window.is_open() and rings().size()==RINGS,"the original window lists the 20 rings (%d)" % rings().size()):return
	pack_ran=true
	await screen()
	if window.has_method("running"):
		await refusals()
		await rolling()
	else:check(false,"다중 강화 rolls one by one in the window")
	world.queue_free()
	await frames()

func open() -> void:
	world.hud.open_enhancement(scroll,world._enhancement_candidates(world._scroll_kind(scroll),world._scroll_mode(scroll),scroll))

func rings() -> Array:
	return window._candidates.filter(func(row: Dictionary) -> bool: return int(row.level)==2)

func screen() -> void:
	window.select_target(str(rings()[0].target_id))
	await no_overlap("1 단일 강화")
	check(not shown(INVEN+"Nd_InvenMode/Nd_Grade"),"단일: the authored-hidden 등급 row stays off the Adena line")
	check(drawn("Nd_Common/Nd_Slot/Inventory_Slot0/Sp_IconSample") and drawn("Nd_Common/Nd_Slot/Inventory_Slot1/Sp_IconSample"),"단일: 주문서 and 대상 slots are drawn")
	window._set_multi(true)
	await no_overlap("2 다중 강화")
	for index: int in 8:window._toggle_pick(str(rings()[index].target_id))
	window._set_goal(4)
	await no_overlap("3 다중 강화 8개")
	check(not shown("Nd_Common/Nd_Slot/Inventory_Slot0") and not shown("Nd_Common/Nd_Slot/Inventory_Slot1"),"다중: only the page's own slot")
	check(drawn("Nd_Slot_Multi/Inventory_Slot/Sp_IconSample") and texts().has(str(SCROLLS)),"다중: the centre slot draws the 주문서 and its count")
	var list: Node=node_of("Nd_Enchant_Multi/ListView_Item")
	var cells: Array=(list.get_meta("source_list_content") as Node).get_children() if list!=null and list.has_meta("source_list_content") else []
	check(cells.size()==8,"다중: ListView_Item holds the 8 picked items (%d)" % cells.size())
	check(int(window.scrolls_needed())==16 and texts().any(func(t: String) -> bool: return t=="주문서 필요 수량 16"),"16 scrolls from +2 to +4")
	check(shown("Nd_Common/Enchant_Base_Unsafety")==bool(window.series_quote().unsafe),"an unsafe goal has the red frame")
	check(basis_shown().size()==1,"(%d) the last pick is outlined for 동일 장비 선택" % basis_shown().size())
	if window.series_quote().unsafe:check(shown("Nd_Enchant_Multi/Nd_Money/Text_0"),"an unsafe goal shows the warning")
	window._set_auto(true)
	await no_overlap("4 다중 강화 AUTO")
	window._open_select_mode()
	await no_overlap("5 일괄 선택")
	check(shown(INVEN+"Nd_SelectMode") and not shown(INVEN+"Nd_InvenMode"),"일괄 선택 takes the bag list's place")
	window._pick_levels()
	window._set_auto(false)
	await no_overlap("6 전체 선택")
	check(shown(INVEN+"Nd_InvenMode") and window.picked().size()==RINGS,"확인 returns to the list with every ring picked")
	var limit: int=int(DEF.row("ConstantData",53162).get("Value",0))
	check(limit==WINDOW.MULTI_MAX,"MULTI_MAX is ConstantData 53162 (%d)" % limit)
	world.hud.show_message("체력 회복제 (각인) · HP 59 회복")
	await frames()
	await shot("7 메시지")
	check(message_clear(),"a system message (automatic potion) crosses no window text")

func refusals() -> void:
	window._reset_multi()
	window._pick_levels()
	window._set_goal(4)
	var gold: int=world.gold
	world.gold=0
	check(str(window._multi_requested().get("refused",""))=="adena" and not window.running(),"too little Adena for the goal: refused")
	world.gold=gold
	var row: Dictionary=window._scroll_row.duplicate()
	window._scroll_row["count"]=39
	check(str(window._multi_requested().get("refused",""))=="scroll" and int(world.inventory[scroll])==SCROLLS,"39 of 40 scrolls: refused, none used")
	window._scroll_row=row

func rolling() -> void:
	lucky=_lucky()
	# +2 -> +3 of two rings.
	window._reset_multi()
	for index: int in 3:window._toggle_pick(str(rings()[index].target_id))
	window._set_goal(3)
	var before: Dictionary=ledger(world.inventory,world.item_instances,world.gold)
	check(str(window._multi_requested().get("started",""))=="multi" and window.running() and int(world.inventory[scroll])==SCROLLS,"강화 시작: the first roll waits for its gauge")
	await frames(10)
	check(shown("Nd_Progress/Nd_Btn_03/Nd_Gauge") and texts().has("강화 중지"),"the +3 gauge runs and the button is 강화 중지")
	await no_overlap("8 진행")
	window._toggle_pick(str(rings()[5].target_id))
	window._set_goal(9)
	check(window.picked().size()==3 and window.goal()==3,"the running series keeps its items and goal")
	for want: int in [1,2]:
		if not await rolled(want):return
		var live: Dictionary=ledger(world.inventory,world.item_instances,world.gold)
		var saved: Dictionary=JSON.parse_string(FileAccess.get_file_as_string(world.save_path()))
		var disk: Dictionary=ledger(saved.get("inventory",{}),saved.get("item_instances",{}),int(saved.get("gold",-1)))
		check(live==disk,"roll %d is on disk before the next one: %s / %s" % [want,str(live),str(disk)])
		check(int(live.scrolls)==SCROLLS-want and int(live.gold)<int(before.gold),"roll %d took one scroll and its fee" % want)
	check(texts().has(str(SCROLLS-2)) and window._level_texts[str(window.picked()[0])].size()==2,"the page follows each roll")
	check(window._level_texts[str(window.picked()[0])].all(func(cell: Array) -> bool: return cell[0].source_nodes[cell[1]].get_meta("source_text").source_lines[0]=="+3"),"the rolled ring reads +3 in both lists")
	await no_overlap("10 두 번째 뒤")
	var made: int=window._series.rolls
	window._stop_series()
	await frames(10)
	var after: Dictionary=ledger(world.inventory,world.item_instances,world.gold)
	check(not window.running() and str(window.last_series.stop)=="cancel" and int(after.scrolls)==SCROLLS-made,"강화 중지 keeps the %d rolls: %s" % [made,str(window.last_series)])
	await create_timer(1.2).timeout
	check(ledger(world.inventory,world.item_instances,world.gold)==after,"nothing is rolled after 강화 중지")
	await shot("9 결과")
	window.end_presentation()
	await frames()
	# Closing the window mid-series.
	window._reset_multi()
	for index: int in 3:window._toggle_pick(str(rings()[index].target_id))
	window._set_goal(3)
	window._multi_requested()
	if not await rolled(1):return
	after=ledger(world.inventory,world.item_instances,world.gold)
	window._close_requested()
	await create_timer(1.2).timeout
	check(not window.is_open() and not window.running() and ledger(world.inventory,world.item_instances,world.gold)==after,"closing the window ends the series and it stays closed")
	# The last scroll: the items that are still there are not reported 소실.
	var kept: Dictionary=window._multi_detail(world.hud,[{"target_id":ring_target(),"name":"r","level":2}],"scroll")
	window._candidates=[]
	var listed: Dictionary=window._multi_detail(world.hud,[{"target_id":ring_target(),"name":"r","level":2}],"scroll")
	check(str(listed.rows[0].next)=="+2" and listed.rows==kept.rows,"a kept item is not 소실 when the scroll is used up: "+str(listed.rows))

## A seed whose first draws are all the lowest: every roll here succeeds.
func _lucky() -> int:
	var rng:=RandomNumberGenerator.new()
	for value: int in range(1,200000):
		rng.seed=value
		if rng.randf()<0.02 and rng.randf()<0.02 and rng.randf()<0.02:return value
	return 1

func ring_target() -> String:
	for uid: String in world.item_instances:
		var row: Dictionary=world.item_instances[uid]
		if int(row.get("level",0))==2 and int(row.get("record",{}).get("source_item_class_id",0))==RING:return str(row.name)+"@@@"+uid
	return ""

func rolled(count: int) -> bool:
	for i: int in 1200:
		if not window.running() or window._series.rolls>=count:break
		world.rng.seed=lucky
		await process_frame
	return check(window.running() and window._series.rolls==count,"roll %d was made and the series still runs" % count)

func ledger(inventory: Dictionary, items: Dictionary, gold: int) -> Dictionary:
	var levels: Array=[]
	for uid: String in items:
		var row: Dictionary=items[uid]
		if str(row.get("name",""))==str(world.item_instances.get(uid,{}).get("name","-")) and row.has("level") and int(world.item_instances[uid].get("record",{}).get("source_item_class_id",0))==RING:levels.append("%s:%d" % [uid,int(row.level)])
	levels.sort()
	return {"scrolls":int(inventory.get(scroll,0)),"levels":levels,"gold":gold}

## --- Reading the drawn window -------------------------------------------------

func node_of(suffix: String) -> Node:
	var located: Dictionary=NamedTree.locate(window._scene,window._last_out,suffix)
	return located.player.source_nodes.get(located.offset) if located.get("ok",false) else null

func shown(suffix: String) -> bool:
	var node: Node=node_of(suffix)
	return node is CanvasItem and (node as CanvasItem).is_visible_in_tree()

func drawn(suffix: String) -> bool:
	return shown(suffix) and node_of(suffix).get_child_count()>0

## The red outlines (Img_Enchant) drawn in the bag list.
func basis_shown() -> Array:
	return window._scene.find_children("*","Node2D",true,false).filter(func(node: Node) -> bool:
		return (node as CanvasItem).modulate.is_equal_approx(Color(1.0,0.16,0.12)) and (node as CanvasItem).is_visible_in_tree())

## [text, rect on the screen] of every drawn window text outside the scrolling lists.
func labels(scene: Node=null) -> Array:
	if scene==null:scene=window._scene
	var found: Array=[]
	for node: Node in scene.find_children("*","Node2D",true,false):
		if not node.has_meta("source_text") or not (node as CanvasItem).is_visible_in_tree():continue
		var up: Node=node
		while up!=scene and not up.name in ["SourceOriginalScrollContent","SourceOriginalListRows"]:up=up.get_parent()
		if up!=scene:continue
		var label: Node=node.get_meta("source_text")
		var lines: PackedStringArray=label.source_lines
		if "".join(lines).strip_edges().is_empty():continue
		var size: int=int(label.original_options.fontSize)
		var extent:=Vector2(0.0,METRICS.line_height(label.original_font,size)*float(lines.size()))
		for line: String in lines:extent.x=maxf(extent.x,METRICS.width(label.original_font,line,size))
		var anchor: Array=label.original_options.widgetOptions.anchorPoint
		var place: Transform2D=(node as Node2D).get_global_transform_with_canvas()
		var rect: Rect2=place*Rect2(Vector2(-float(anchor[0])*extent.x,-(1.0-float(anchor[1]))*extent.y),extent)
		found.append(["\n".join(lines),rect.grow_individual(0.0,-rect.size.y*0.2,0.0,-rect.size.y*0.2)])
	return found

## The HUD's message line (MessBoxHUDBotLayout) against the window's texts.
func message_clear() -> bool:
	var scene: Node=world.hud.original_main_ui_controller._system_message_scene
	var line: Array=labels(scene)
	evidence["message"]=line.map(func(row: Array) -> String: return row[0])
	return line.size()==1 and str(line[0][0]).contains("HP 59 회복") and labels().all(func(row: Array) -> bool: return not row[1].intersects(line[0][1]))

func texts() -> Array:
	return labels().map(func(row: Array) -> String: return row[0])

func no_overlap(stage: String) -> void:
	await frames(6)
	await shot(stage)
	var rows: Array=labels()
	var crossed: Array=[]
	for a: int in rows.size():
		for b: int in range(a+1,rows.size()):
			if rows[a][1].intersects(rows[b][1]):crossed.append([rows[a][0],rows[b][0]])
	check(rows.size()>5 and crossed.is_empty(),"%s: no window text overlaps another (%d texts): %s" % [stage,rows.size(),str(crossed)])

func shot(stage: String) -> void:
	var dir: String=OS.get_environment("TWILIGHT_ENCHANT_SHOT")
	if dir.is_empty() or DisplayServer.get_name()=="headless":return
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(dir.path_join(stage.get_slice(" ",0)+".png"))
