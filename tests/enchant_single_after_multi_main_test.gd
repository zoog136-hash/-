extends "res://tests/enchant_multi_original_screen_main_test.gd"
## Phone report 523.2064 "다중강화후 개별 강화가 안돼": after a 다중 강화 every way
## back to 단일 강화 rolls, on actual Main with real touches on the original
## window (tab, list slot, 강화 시작, result screen, 닫기).
const ALL="Enchant_All_Layout/"
const START=ALL+"Nd_Enchant_Btn/Nd_Enchant/Btn_Enchant"
const SINGLE=ALL+"Nd_Common/Tab/Nd_Single/Btn_Single_Off"
const MULTI=ALL+"Nd_Common/Tab/Nd_Multi/Btn_Multi_Off"
const WEAPON: int=27
const WEAPON_SCROLL: int=6401
const CLOSE="Enchant_Inventory_Layout/Nd_Inven/Btn_Close"

func run() -> void:
	if PRESENCE.absent(self,"ENCHANT_SINGLE_AFTER_MULTI_RESULT","the original enchant window on actual Main"):return
	await original()
	print("ENCHANT_SINGLE_AFTER_MULTI_RESULT ",JSON.stringify({"checks":checks,"failures":failures,"evidence":evidence}))
	quit(0 if failures.is_empty() else 1)

func refusals() -> void:pass
func rolling() -> void:pass

func point(suffix: String, holder: Dictionary={}) -> Vector2:
	var located: Dictionary=NamedTree.locate(holder.get("scene",window._scene),holder.get("out",window._last_out),suffix)
	if not located.get("ok",false):return Vector2.INF
	var node: Variant=located.player.source_nodes.get(located.offset)
	if not (is_instance_valid(node) and node is CanvasItem and node.is_visible_in_tree() and node.has_meta("source_button")):return Vector2.INF
	var area: Variant=node.get_meta("source_button").get("_input_area")
	return area.get_global_transform_with_canvas()*(area.size*0.5) if area is Control else Vector2.INF

func touch(at: Vector2) -> void:
	for pressed: bool in [true,false]:
		var event:=InputEventScreenTouch.new()
		event.index=0
		event.position=at
		event.pressed=pressed
		root.push_input(event,true)
		await process_frame
	await frames(3)

func tap(suffix: String, label: String) -> bool:
	var at: Vector2=point(suffix)
	if not check(at.is_finite(),label+": the button is shown and can be touched"):return false
	await touch(at)
	return true

func slot(id: String, label: String) -> bool:
	for index: int in window._candidates.size():
		if str(window._candidates[index].target_id)!=id:continue
		var bag: RefCounted=window._bag
		if is_instance_valid(bag.content):
			bag.content.position.y=clampf(bag.top-bag.pitch*float(maxi(0,index/4-1)),bag.bottom,bag.top)
			bag.moved=0.0
			await frames(4)
		var line: Dictionary=window._lines[index/4]
		var at: Vector2=point(str(line.prefix)+WINDOW.SET_SLOTS[index%4]+"/Btn",line)
		if not check(at.is_finite(),label+": the item's slot can be touched"):return false
		await touch(at)
		return true
	return check(false,label+": the item is listed")

func dismiss() -> void:
	for i: int in 1200:
		if not window.is_presenting():break
		if window.result_screen()!=null and window.result_screen().is_open():await touch(Vector2(1000,450))
		else:await process_frame
	check(not window.is_presenting(),"the result can be left")
	while not root.find_children("TouchGuard*","Node",true,false).is_empty():await process_frame
	# The banner of a short result lies on the tab row while it plays.
	for i: int in 1200:
		if window._banner.is_empty() and window._banner_next.is_empty():break
		await process_frame

## A 다중 강화 by touches over `ids`, all results as wanted in one round, then ended.
func multi_run(ids: Array, results: Array, goal: int, label: String, ending: String="done") -> void:
	if not window.multi:await tap(MULTI,label+" 다중 tab")
	window._reset_multi()
	for id: String in ids:await slot(id,label)
	await tap(ALL+"Nd_Enchant_Multi/Nd_Progress/Nd_Btn_%02d/Btn_Off" % goal,label+" goal")
	await tap(START,label+" 강화 시작")
	if not check(window.running(),label+": the series runs"):return
	hold()
	roll(seed_for(ids,results))
	match ending:
		"stop":await tap(START,label+" 강화 중지")
		"close":await tap(CLOSE,label+" 닫기")
	await frames(3)
	check(not window.running(),label+": the series is over")
	if ending!="close" and ending!="showing":await dismiss()

## 단일 강화 by touches: it rolls exactly once, and once more after its result.
func single(label: String) -> void:
	if window.multi:await tap(SINGLE,label+" 단일 tab")
	for time: String in ["first","second"]:
		var rows: Array=window._candidates.filter(func(row: Dictionary) -> bool:return int(row.level)<4)
		if not check(not rows.is_empty(),label+": items are listed"):return
		var id: String=str(rows[0].target_id)
		await slot(id,label)
		check(window.selected()==id,"%s: a touch selects the item (%s)" % [label,time])
		var before: int=int(world.inventory.get(window.scroll_name(),0))
		var name: String=window.scroll_name()
		var level: int=ring_level(id)
		world.rng.seed=seed_for([id],["success"])
		await tap(START,label+" 강화 시작 "+time)
		check(before-int(world.inventory.get(name,0))==int(rows[0].get("count",1)) and ring_level(id)==level+1,"%s: 강화 시작 rolls the item once (%s): %d -> %d scrolls, +%d -> +%d %s" % [label,time,before,int(world.inventory.get(name,0)),level,ring_level(id),str(state())])
		await dismiss()

func state() -> Dictionary:
	return {"multi":window.multi,"tab":window.tab(),"running":window.running(),"presenting":window.is_presenting(),"open":window.is_open(),"picked":window.picked().size(),"listed":window._candidates.size(),"quiet":world.enhancement_series_quiet,"batch":not world._enhancement_batch.is_empty(),"presentation":window._presentation.keys()}

func reopen() -> void:
	if window.is_open():await tap(CLOSE,"닫기")
	check(not window.is_open(),"the window closed")
	open()
	await frames(20)
	window=world.hud.original_main_ui_controller.enchant_window()

func ids(count: int) -> Array:
	return rings().slice(0,count).map(func(row: Dictionary) -> String:return str(row.target_id))

func screen() -> void:
	check(SUPPLY.commit(world,[{"item_class_id":RING,"amount":80,"bless_raw":1,"enchant":2}],{"kind":"qa_single_after"}),"more rings")
	open()
	await frames(20)
	await single("0 before any 다중")
	await multi_run(ids(3),["success","success","success"],3,"1 done")
	await single("1 same window")
	await multi_run(ids(3),["success","destroy","success"],3,"2 소실")
	await single("2 same window, after 소실")
	await multi_run(ids(3),["success","success","success"],5,"3 stopped","stop")
	await single("3 after 강화 중지")
	await multi_run(ids(3),["success","success","success"],3,"4 done")
	await reopen()
	check(not window.multi and window.picked().is_empty() and window.goal()==0,"4 reopened: the window starts on 단일 강화 with nothing picked: "+str(state()))
	var id: String=ids(1)[0]
	await slot(id,"4")
	var had: int=int(world.inventory[scroll])
	world.rng.seed=seed_for([id],["success"])
	var was: int=ring_level(id)
	await tap(START,"4 reopened 강화 시작")
	check(int(world.inventory[scroll])==had-1 and ring_level(id)==was+1,"4 reopened: 강화 시작 on one item rolls without touching a tab: "+str(state()))
	await dismiss()
	await single("4 reopened")
	await multi_run(ids(3),["success","success","success"],5,"5 closed while running","close")
	await reopen()
	await single("5 closed while running")
	await multi_run(ids(3),["success","success","success"],3,"6 closed under the result","showing")
	if window.is_open():
		window._close_requested()
		await frames(5)
	await preload("res://tests/support/touch_calm.gd").wait(self)
	await reopen()
	await single("6 closed under the result")
	await kinds()

## A weapon, armour, and scrolls running out: each through 다중 강화 first.
func kinds() -> void:
	for row: Array in [["7 방어구",2802,6411,13],["8 무기",WEAPON,WEAPON_SCROLL,40]]:
		var label: String=row[0]
		if not check(SUPPLY.commit(world,[{"item_class_id":row[1],"amount":8,"bless_raw":1,"enchant":0},{"item_class_id":row[2],"amount":row[3],"bless_raw":1,"enchant":0}],{"kind":"qa_single_"+str(row[1])}),label+": supplied"):continue
		if window.is_open():await tap(CLOSE,label+" 닫기")
		scroll=scroll_of(int(row[2]))
		open()
		await frames(20)
		window=world.hud.original_main_ui_controller.enchant_window()
		var own: Array=window._candidates.filter(func(entry: Dictionary) -> bool:return int(entry.level)==0 and int(world.item_instances[str(entry.target_id).get_slice("@@@",1)].get("record",{}).get("source_item_class_id",0))==int(row[1])).map(func(entry: Dictionary) -> String:return str(entry.target_id))
		if not check(own.size()>=4,label+": listed %d" % own.size()):continue
		await tap(MULTI,label+" 다중 tab")
		for id: String in own.slice(0,3):await slot(id,label)
		await tap(ALL+"Nd_Enchant_Multi/Nd_Progress/Nd_Btn_02/Btn_Off",label+" goal")
		await tap(START,label+" 강화 시작")
		for i: int in 1200:
			if not window.running():break
			await process_frame
		check(own.slice(0,3).all(func(id: String) -> bool:return ring_level(id)==2),label+": the series ends by itself at +2: "+str(own.slice(0,3).map(ring_level)))
		await dismiss()
		await one(own[3],label+" same window")
		await tap(CLOSE,label+" 닫기")
		open()
		await frames(20)
		await one(own[4],label+" reopened")
		await one(own[0],label+" an item the series raised")

	# The scrolls run out in the series; another stack is picked on 주문서.
	var spare: String=scroll
	if not check(SUPPLY.commit(world,[{"item_class_id":2802,"amount":4,"bless_raw":1,"enchant":0}],{"kind":"qa_single_out"}),"9 supplied"):return
	await tap(CLOSE,"9 닫기")
	scroll=scroll_of(6411)
	open()
	await frames(20)
	var own: Array=window._candidates.filter(func(entry: Dictionary) -> bool:return int(entry.level)==0).map(func(entry: Dictionary) -> String:return str(entry.target_id))
	await tap(MULTI,"9 다중 tab")
	for id: String in own.slice(0,2):await slot(id,"9")
	await tap(ALL+"Nd_Enchant_Multi/Nd_Progress/Nd_Btn_02/Btn_Off","9 goal")
	await tap(START,"9 강화 시작")
	for i: int in 1200:
		if not window.running():break
		await process_frame
	await dismiss()
	check(int(world.inventory.get(scroll,0))==0 and window.is_open() and window._candidates.is_empty(),"9 the series used the last scroll: %d %s" % [int(world.inventory.get(scroll,0)),str(state())])
	await tap("Enchant_Inventory_Layout/Nd_Inven/Nd_InvenMode/Nd_Tab/Nd_Equipment/Btn_Equip_Off","9 주문서 tab")
	var rows: Array=window._listing(world.hud)
	for index: int in rows.size():
		if str(rows[index].name)!=spare:continue
		var line: Dictionary=window._lines[index/4]
		await touch(point(str(line.prefix)+WINDOW.SET_SLOTS[index%4]+"/Btn",line))
		break
	await frames(20)
	check(window.scroll_name()==spare and not window._candidates.is_empty(),"9 the other scroll lists its items: "+window.scroll_name()+str(state()))
	var next: Array=window._candidates.filter(func(entry: Dictionary) -> bool:return int(entry.level)<2)
	if check(not next.is_empty(),"9 a weapon is listed"):await one(str(next[0].target_id),"9 another scroll")

func scroll_of(id: int) -> String:
	for uid: String in world.item_instances:
		if int(world.item_instances[uid].get("record",{}).get("source_item_class_id",0))==id:return str(world.item_instances[uid].name)
	return ""

## One 단일 강화 of `id` by touches.
func one(id: String, label: String) -> void:
	if window.multi:await tap(SINGLE,label+" 단일 tab")
	await slot(id,label)
	var name: String=window.scroll_name()
	var before: int=int(world.inventory.get(name,0))
	var level: int=ring_level(id)
	world.rng.seed=seed_for([id],["success"])
	await tap(START,label+" 강화 시작")
	check(before-int(world.inventory.get(name,0))>=1 and ring_level(id)>level,"%s: rolls: +%d -> +%d %s" % [label,level,ring_level(id),str(state())])
	await dismiss()
