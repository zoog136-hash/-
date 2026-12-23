extends SceneTree
## 다중 강화 on the original Enchant_All / Enchant_Inventory (user report
## 2026-12-22: the 일괄 선택 window over the bag list, a black centre slot,
## overlapping bottom texts).
## Always: the rounds of the series over a fake world (one roll per item and
## round, one save per round and for the whole 안전 구간, a refused save, going
## on past a failed or destroyed item, 중지, scroll and Adena running out).
## With the pack (--source523-pack), actual Main at 2000x897 with 20 +2 rings
## and 883 original 장신구 마법 주문서 (각인) #226992:
##  - no two window texts overlap: single, multi, 일괄 선택, running;
##  - 다중 has its one slot (the 주문서, drawn) and lists the picked items;
##  - 일괄 선택 takes the list's place; 등급 row stays off as authored;
##  - ConstantData 53162 items at most; too few scrolls / Adena are refused;
##  - a round rolls every picked item once; after it the file on disk already
##    holds all its scrolls, fees and item levels; 강화 중지 and closing the
##    window keep the rounds made and roll nothing more;
##  - a 유지 and a 소실 in the middle do not stop the rest, and a new Main on
##    the same save after closing mid-series holds the same items, scrolls
##    and Adena.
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
var unhurt: int=0

class FakeHud extends Node:
	var messages: Array[String]=[]
	var opened: Array=[]
	func show_message(text: String) -> void:messages.append(text)
	func append_log(_text: String) -> void:pass
	func open_enhancement(name: String, rows: Array) -> void:opened.append([name,rows])

class FakeDeath extends RefCounted:
	func blocked() -> bool:return false

class FakeWorld extends Node:
	var hp: int=10
	var death_recovery:=FakeDeath.new()
	var hud:=FakeHud.new()
	var item_instances: Dictionary={"a":{"level":0},"b":{"level":0},"c":{"level":0}}
	var inventory: Dictionary={"s":20}
	var gold: int=1000
	var enhancement_failures: int=0
	var enhancement_series_quiet: bool=false
	var enhancement_series_last: Dictionary={}
	var results: Array[String]=[]
	## Item levels below this are the 안전 구간.
	var safe: int=0
	var saves: int=0
	var save_fails: bool=false
	var held: Array=[]
	func enhancement_batch_begin() -> bool:
		held=[item_instances.duplicate(true),inventory.duplicate(true),gold]
		return true
	func enhancement_batch_drop() -> void:held=[]
	func enhancement_batch_commit() -> bool:
		if save_fails:
			item_instances=held[0];inventory=held[1];gold=held[2]
			return false
		saves+=1
		return true
	func _enhancement_stock(_n: String, _c: int) -> Dictionary:return {}
	func _scroll_kind(_n: String, _r: Dictionary={}) -> String:return "armor"
	func _scroll_mode(_n: String) -> String:return "normal"
	func _parse_enhancement_target(raw: String) -> Dictionary:return {"id":raw,"name":raw}
	func _item_instance_level(id: String, _n: String) -> int:return int(item_instances[id].level)
	func _enhancement_candidates(_k: String, _m: String, _n: String) -> Array:return item_instances.keys()
	func _enhancement_powder_text(amount: int) -> String:return str(amount)
	func _request_general_save() -> void:pass
	func _item_locked(_n: String, id: String="") -> bool:return item_instances.get(id,{}).get("locked",false)
	func enhancement_series_quote(_n: String, raws: Array, _goal: int) -> Dictionary:
		return {"scrolls":1,"cost":10,"unsafe":int(item_instances[raws[0]].level)>=safe,"blocked":raws if item_instances[raws[0]].get("blocked",false) else []}
	func _attempt_enhancement(_n: String, id: String) -> void:
		var result: String=results.pop_front() if not results.is_empty() else "success"
		if result=="refused":return
		var from: int=int(item_instances[id].level)
		inventory.s-=1
		gold-=10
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
	if check(ResourceLoader.exists(SERIES),"the series is there"):series()
	if PRESENCE.definitions() and not OS.get_environment("TWILIGHT_SOURCE_UI").is_empty():await original()
	print("ENCHANT_MULTI_SCREEN_RESULT ",JSON.stringify(PRESENCE.partial({"checks":checks,"failures":failures,"evidence":evidence},pack_ran,"original 다중 강화 screen on actual Main")))
	quit(0 if failures.is_empty() else 1)

## --- The series over a fake world ---------------------------------------------

func _fake(results: Array[String], goal: int) -> Array:
	var fake:=FakeWorld.new()
	fake.add_child(fake.hud)
	fake.results=results
	root.add_child(fake)
	return [fake,load(SERIES).new(fake,"s",["a","b","c"],goal)]

func levels(fake: FakeWorld) -> Array:
	return fake.item_instances.values().map(func(row: Dictionary) -> int: return int(row.level))

func series() -> void:
	var pair: Array=_fake([],2)
	var fake: FakeWorld=pair[0]
	var run_: RefCounted=pair[1]
	check(run_.next_level()==1 and not run_.next_is_safe() and run_.round_once()==3 and fake.inventory.s==17 and levels(fake)==[1,1,1] and fake.saves==1 and not fake.enhancement_series_quiet,"a round is one roll of every item and one save; the single roll presents again between rounds")
	check(run_.next_level()==2 and run_.pending(),"the next round is for +2")
	var stopped: Dictionary=run_.finish(run_.CANCELLED)
	check(fake.inventory.s==17 and int(stopped.rolls)==3 and stopped.stop=="cancel" and levels(fake)==[1,1,1],"중지 keeps the round made: "+str(stopped))
	check(run_.round_once()==0 and fake.inventory.s==17,"no roll after 중지")
	check(fake.hud.opened.size()==1,"the target list is refreshed once at the end")
	fake.free()
	# Different levels: every item below the goal rises by its own +1.
	pair=_fake([],4)
	pair[0].item_instances.b.level=3
	check(pair[1].round_once()==3 and levels(pair[0])==[1,4,1] and pair[1].results=={"b":"goal"} and pair[1].round_once()==2 and levels(pair[0])==[2,4,2],"items at different levels rise together, the one at the goal is done")
	pair[0].free()
	# 안전 구간 up to +3 (a and c) and +0 for nothing else: straight through, one save.
	pair=_fake([],5)
	pair[0].safe=3
	check(pair[1].next_is_safe() and pair[1].round_once()==9 and levels(pair[0])==[3,3,3] and pair[0].saves==1 and not pair[1].next_is_safe(),"the 안전 구간 runs through at once and is one save: "+str(levels(pair[0])))
	check(pair[1].round_once()==3 and levels(pair[0])==[4,4,4] and pair[0].saves==2,"then +1 per round")
	pair[0].free()
	pair=_fake([],5)
	pair[0].safe=3
	pair[0].item_instances.b.level=2
	check(pair[1].round_once()==3 and levels(pair[0])==[1,3,1] and not pair[1].next_is_safe() and pair[1].round_once()==3 and levels(pair[0])==[2,4,2],"the first item at the end of its 안전 구간 ends the straight run")
	pair[0].free()
	# The save of a round is refused: the round did not happen.
	pair=_fake(["success","success","success","maintain","destroy"],5)
	pair[1].round_once()
	pair[0].save_fails=true
	check(pair[1].round_once()==0 and levels(pair[0])==[1,1,1] and pair[0].inventory.s==17 and pair[1].rolls==3 and pair[1].steps.size()==3 and pair[1].results.is_empty() and pair[1].failed==0,"a refused save takes the whole round back")
	var refused: Dictionary=pair[1].finish(pair[1].CANCELLED)
	check(refused.stop=="save" and "저장 실패" in pair[0].hud.messages[-1] and not pair[1].pending(),"and ends the series with the reason: "+str(pair[0].hud.messages))
	pair[0].free()
	pair=_fake(["maintain","destroy","success"],1)
	while pair[1].round_once()>0:pass
	var went_on: Dictionary=pair[1].finish()
	check(went_on.stop=="" and int(went_on.rolls)==3 and int(went_on.reached)==1 and int(went_on.failed)==2 and went_on.results=={"a":"maintain","b":"destroy","c":"goal"},"a failed and a destroyed item do not stop the rest, and are not rolled again: "+str(went_on))
	pair[0].free()
	pair=_fake([],9)
	pair[0].inventory.s=2
	while pair[1].round_once()>0:pass
	var dry: Dictionary=pair[1].finish()
	check(dry.stop=="scroll" and pair[0].inventory.s==0 and dry.results.is_empty(),"the scroll running out ends it; no item is reported lost")
	check(pair[0].hud.opened[0][1].is_empty(),"a used-up scroll lists no target")
	pair[0].free()
	pair=_fake([],9)
	pair[0].gold=25
	while pair[1].round_once()>0:pass
	check(pair[1].finish().stop=="adena" and pair[0].gold==5 and pair[0].inventory.s==18 and "아데나" in pair[0].hud.messages[-1],"too little Adena ends it before the roll and says so: "+str(pair[0].hud.messages))
	pair[0].free()
	pair=_fake([],1)
	pair[0].item_instances.b.blocked=true
	pair[0].item_instances.erase("a")
	while pair[1].round_once()>0:pass
	var skipped: Dictionary=pair[1].finish()
	check(skipped.results=={"a":"missing","b":"blocked","c":"goal"} and int(skipped.rolls)==1,"an item without a rule or gone is passed over: "+str(skipped))
	pair[0].free()
	pair=_fake(["refused","success"],1)
	pair[0].item_instances.c.locked=true
	while pair[1].round_once()>0:pass
	var one: Dictionary=pair[1].finish()
	check(one.stop=="" and one.results=={"a":"refused","b":"goal","c":"locked"} and pair[0].inventory.s==19,"one refused and one locked item are passed over: "+str(one))
	pair[0].free()
	pair=_fake(["refused","refused","success"],1)
	while pair[1].round_once()>0:pass
	check(pair[1].finish().stop=="refused" and pair[0].inventory.s==20,"refusals in a row end it")
	pair[0].free()
	pair=_fake([],3)
	pair[1].round_once()
	pair[0].hp=0
	while pair[1].round_once()>0:pass
	check(pair[1].finish().stop=="death" and pair[0].inventory.s==17,"nothing is rolled for a dead character")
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
	quiet()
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
	else:check(false,"다중 강화 runs in the window")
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
	check(not shown("Nd_Btn_Auto") and not shown("Nd_Auto_Enchant"),"다중 has no AUTO switch")
	window._open_select_mode()
	await no_overlap("5 일괄 선택")
	check(shown(INVEN+"Nd_SelectMode") and not shown(INVEN+"Nd_InvenMode"),"일괄 선택 takes the bag list's place")
	window._pick_levels()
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
	lucky=_seed(0.0)
	# Three rings from +2, stopped after their first round.
	window._reset_multi()
	for index: int in 3:window._toggle_pick(str(rings()[index].target_id))
	window._set_goal(4)
	var picks: Array=window.picked().duplicate()
	var before: Dictionary=ledger(world.inventory,world.item_instances,world.gold)
	check(str(window._multi_requested().get("started",""))=="multi" and window.running() and int(world.inventory[scroll])==SCROLLS,"강화 시작: the first round waits for its gauge")
	hold()
	await frames(10)
	check(shown("Nd_Progress/Nd_Btn_03/Nd_Gauge") and texts().has("강화 중지"),"the +3 gauge runs and the button is 강화 중지")
	await no_overlap("8 진행")
	window._toggle_pick(str(rings()[5].target_id))
	window._set_goal(9)
	check(window.picked().size()==3 and window.goal()==4,"the running series keeps its items and goal")
	if not await round_of(picks,["success","success","success"]):return
	var live: Dictionary=ledger(world.inventory,world.item_instances,world.gold)
	var saved: Dictionary=JSON.parse_string(FileAccess.get_file_as_string(world.save_path()))
	var disk: Dictionary=ledger(saved.get("inventory",{}),saved.get("item_instances",{}),int(saved.get("gold",-1)))
	check(live==disk,"the round is on disk before the next one: %s / %s" % [str(live),str(disk)])
	check(picks.all(func(id: String) -> bool: return ring_level(id)==3) and int(live.scrolls)==SCROLLS-3 and int(live.gold)<int(before.gold),"the round raised the three rings by one, for one scroll and fee each")
	check(texts().has(str(SCROLLS-3)) and picks.all(func(id: String) -> bool: return level_texts(id)==["+3","+3"]),"the page follows the round: all three read +3 in both lists")
	check(shown("Nd_Progress/Nd_Btn_04/Nd_Gauge") and not shown("Nd_Progress/Nd_Btn_03/Nd_Gauge"),"the gauge is on +4 now")
	await no_overlap("10 첫 차례 뒤")
	root.propagate_notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	await frames(2)
	check(window.running() and window.is_open(),"the phone's back button does not stop a running 다중 강화")
	window._stop_series()
	await frames(10)
	var after: Dictionary=ledger(world.inventory,world.item_instances,world.gold)
	check(not window.running() and str(window.last_series.stop)=="cancel" and int(window.last_series.rolls)==3 and after==live,"강화 중지 keeps the round: "+str(window.last_series))
	await create_timer(1.2).timeout
	check(ledger(world.inventory,world.item_instances,world.gold)==after,"nothing is rolled after 강화 중지")
	await shot("9 결과")
	window.end_presentation()
	await frames()
	# Closing the window mid-series, here on its own timer.
	window._reset_multi()
	picks=rings().slice(0,3).map(func(row: Dictionary) -> String: return str(row.target_id))
	for id: String in picks:window._toggle_pick(id)
	window._set_goal(9)
	var value: int=seed_for(picks,["success","success","success"])
	window._multi_requested()
	world.rng.seed=value
	for i: int in 3000:
		if not window.running() or window._series.rolls>0:break
		await process_frame
	check(window.running() and window._series.rolls==3,"the round comes by itself, all three at once")
	after=ledger(world.inventory,world.item_instances,world.gold)
	window._close_requested()
	await create_timer(1.2).timeout
	check(not window.is_open() and not window.running() and ledger(world.inventory,world.item_instances,world.gold)==after,"closing the window ends the series and it stays closed")
	await failures_go_on()
	# The last scroll: the items that are still there are not reported 소실.
	var kept: Dictionary=window._multi_detail(world.hud,[{"target_id":ring_target(),"name":"r","level":2}],{"results":{}})
	window._candidates=[]
	var listed: Dictionary=window._multi_detail(world.hud,[{"target_id":ring_target(),"name":"r","level":2}],{"results":{}})
	check(str(listed.rows[0].next)=="+2 미진행" and listed.rows==kept.rows,"a kept item is not 소실 when the scroll is used up: "+str(listed.rows))
	open()
	await frames(10)
	await world_changes()

## A seed whose first 0..100 draw is within 0.4 of `percent`.
func _seed(percent: float) -> int:
	var rng:=RandomNumberGenerator.new()
	for value: int in range(1,200000):
		rng.seed=value
		if absf(rng.randf_range(0.0,100.0)-percent)<0.4:return value
	return 1

## A seed with which one round over `ids` gives `wanted` ("held": 유지 or 하락):
## the single roll's own draws, 0..100 and after a success its leap.
func seed_for(ids: Array, wanted: Array) -> int:
	var rng:=RandomNumberGenerator.new()
	var rows: Array=ids.map(func(id: String) -> Dictionary: return window._listed(id))
	for value: int in range(1,2000000):
		rng.seed=value
		var fits: bool=true
		for index: int in rows.size():
			var at: float=rng.randf_range(0.0,100.0)
			var win: float=float(rows[index].success_chance)
			var held: float=win+float(rows[index].no_change_chance)+float(rows[index].decrease_chance)
			if ("success" if at<win else ("held" if at<held else "destroy"))!=wanted[index]:
				fits=false
				break
			if at<win:rng.randi_range(0,999999)
		if fits:return value
	return 1

## +2 rings: 유지 or 하락, 소실 and three successes, another round, then the
## process ends; a new Main reads the same save.
func failures_go_on() -> void:
	open()
	await frames(10)
	window=world.hud.original_main_ui_controller.enchant_window()
	window._set_multi(true)
	window._reset_multi()
	var picks: Array=rings().slice(0,5).map(func(row: Dictionary) -> String: return str(row.target_id))
	for id: String in picks:window._toggle_pick(id)
	window._set_goal(6)
	var row: Dictionary=window._listed(picks[0])
	var held: bool=float(row.no_change_chance)+float(row.decrease_chance)>0.0
	evidence["chances"]=[row.success_chance,row.no_change_chance,row.decrease_chance,row.destroy_chance]
	var before: Dictionary=ledger(world.inventory,world.item_instances,world.gold)
	var untouched: Array=rings().map(func(entry: Dictionary) -> String: return str(entry.target_id)).filter(func(id: String) -> bool: return not id in picks)
	window._multi_requested()
	if not await round_of(picks,["held" if held else "destroy","destroy","success","success","success"]):return
	var results: Array=window._series.steps.map(func(step: Dictionary) -> String: return step.result)
	check(results[1]=="destroy" and results[0]!="success" and results.slice(2)==["success","success","success"] and window._series.steps.map(func(step: Dictionary) -> String: return step.target)==picks,"a failure and a 소실 go on with the next item, in the picked order: "+str(results))
	check(ring_level(picks[1])==-1 and picks.slice(2).all(func(id: String) -> bool: return ring_level(id)==3),"the others rose by one")
	await no_overlap("11 소실 뒤")
	if not await round_of(picks.slice(2),["success","success","success"]):return
	check(window._series.steps.slice(5).map(func(step: Dictionary) -> String: return step.target)==picks.slice(2),"the next round rolls only what is left")
	var detail: Dictionary=window._multi_detail(world.hud,window._run.before,window._series.outcome(""))
	var lines: Array=detail.rows.map(func(line: Dictionary) -> String: return line.next)
	evidence["rows"]=lines
	check(lines[1]=="소실" and lines.slice(2)==["+4 중지","+4 중지","+4 중지"] and detail.outcome=="success","the result tells 소실 and the stopped ones apart: "+str(lines))
	check(untouched.size()>5 and untouched.all(func(id: String) -> bool: return ring_level(id)==2),"items not picked are untouched")
	var live: Dictionary=ledger(world.inventory,world.item_instances,world.gold)
	check(int(live.scrolls)==int(before.scrolls)-8 and int(before.gold)-int(live.gold)==8*int(row.cost),"eight rolls: eight scrolls and fees")
	still_unhurt("before the restart")
	# The process ends here: no closing save.
	var path: String=world.save_path()
	root.remove_child(world)
	world.free()
	world=load("res://Main.tscn").instantiate()
	root.add_child(world)
	current_scene=world
	check(world.save_path()==path and QA.enter_game(world),"a new Main opens the same save")
	await QA.wait_for_aden_source(self,world)
	world.save_timer=-100000
	quiet()
	var again: Dictionary=ledger(world.inventory,world.item_instances,world.gold)
	check(again==live,"after the restart items, scrolls and Adena are those of the last roll: %s / %s" % [str(live),str(again)])
	open()
	await frames(20)
	window=world.hud.original_main_ui_controller.enchant_window()

func ring_level(target_id: String) -> int:
	return int(world.item_instances.get(target_id.get_slice("@@@",1),{}).get("level",-1))

## While it runs: one ring leaves the bag, one is locked, one is worn, then
## the character dies.
func world_changes() -> void:
	window._set_multi(true)
	window._reset_multi()
	var picks: Array=rings().slice(0,5).map(func(row: Dictionary) -> String: return str(row.target_id))
	picks.push_front(str(window._candidates.filter(func(row: Dictionary) -> bool: return int(row.level)==3)[0].target_id))
	for id: String in picks:window._toggle_pick(id)
	window._set_goal(5)
	var scrolls: int=int(world.inventory[scroll])
	window._multi_requested()
	var before: Array=window._run.before
	var win: Array=["success","success","success","success","success","success"]
	if not await round_of(picks,win):return
	check(picks.map(ring_level)==[4,3,3,3,3,3],"a +3 and five +2 rings rose by one each")
	var name: String=picks[1].get_slice("@@@",0)
	world.item_instances.erase(picks[1].get_slice("@@@",1))
	world.inventory[name]=int(world.inventory[name])-1
	if not world.ui_preferences.has("item_locks"):world.ui_preferences["item_locks"]={}
	world.ui_preferences.item_locks[picks[2]]=true
	world._equip_or_acquire_item(world.item_instances[picks[3].get_slice("@@@",1)].record,false,picks[3].get_slice("@@@",1))
	check(world.equipped_items.values().any(func(worn: Variant) -> bool: return worn is Dictionary and str(worn.get("instance_id",""))==picks[3].get_slice("@@@",1)),"a picked ring is put on while the series runs")
	if not await round_of([picks[0],picks[3],picks[4],picks[5]],win):return
	check(window._series.results=={picks[0]:"goal",picks[1]:"missing",picks[2]:"locked"} and picks.map(ring_level)==[5,-1,3,4,4,4],"the gone and the locked ring are passed over, the worn one is rolled: "+str([window._series.results,picks.map(ring_level)]))
	still_unhurt("다중 강화")
	world.hp=0
	roll(lucky)
	check(window.last_series.stop=="death" and int(world.inventory[scroll])==scrolls-10,"death ends the series: "+str(window.last_series))
	check(window.result_screen().is_open() and str(window.result_screen().result.get("text",""))=="다중 강화 중단 · 목표 달성 1/6","the one result at the end counts the reached goals: "+str(window.result_screen().result.get("text","")))
	window.end_presentation()
	await frames()
	# The same outcome on the full screen (rolls from the group's
	# ShowEnchnatEffectLevel on, enchant_screen_rule_main_test).
	window.present("success","다중 강화 중단 · 목표 달성 1/6",window._multi_detail(world.hud,before,window.last_series))
	await frames(30)
	for touch: int in 2:
		window.result_screen().advance_or_dismiss()
		await frames(10)
	await shot("12 결과")
	var screen: RefCounted=window.result_screen()
	var last: Node2D=screen._lines.get_children().filter(func(node: Node) -> bool: return node is Node2D)[-1]
	var low: float=last.get_global_transform_with_canvas().origin.y
	for step: int in 20:
		var drag:=InputEventScreenDrag.new()
		drag.relative=Vector2(0.0,-60.0)
		screen._pressed=true
		screen._touch(drag,window._blocker)
	await frames()
	await shot("13 결과 끝")
	var moved: float=low-last.get_global_transform_with_canvas().origin.y
	evidence["result_list"]=[low,moved]
	check(screen.is_open() and screen.result.shown_rows.size()==6 and moved>10.0 and moved<200.0,"the result list is dragged to its last line and stays open: %.0f from %.0f" % [moved,low])

func ring_target() -> String:
	for uid: String in world.item_instances:
		var row: Dictionary=world.item_instances[uid]
		if int(row.get("level",0))==2 and int(row.get("record",{}).get("source_item_class_id",0))==RING:return str(row.name)+"@@@"+uid
	return ""

## Nothing but the HUD runs on: a monster or an AI user that killed the
## character would stop the 강화 under test (and draw from world.rng). Death is
## tried on purpose in world_changes only.
func quiet() -> void:
	world.set_process(false)
	world.player.set_physics_process(false)
	world.player.auto_enabled=false
	world.field_population.set_process(false)
	for child: Node in world.get_children():
		if child!=world.hud:child.process_mode=Node.PROCESS_MODE_DISABLED
	world.hp=world._effective_max_hp()
	unhurt=world.hp

func still_unhurt(where: String) -> void:
	check(world.hp>=unhurt and not world.death_recovery.blocked(),"%s: nothing hurt the character (HP %d, at the start %d)" % [where,world.hp,unhurt])

## The running series rolls only when the test says so: the pending ROLL_SECONDS
## timer is dropped, so no roll falls between a seed and its check.
func hold() -> void:
	if not window.running():return
	window._token+=1
	window._run["token"]=window._token

## One round of the held series with this seed set right before it.
func roll(value: int) -> void:
	world.rng.seed=value
	window._roll_round(int(window._run.token))
	hold()

## One round over `ids` (what is still in the series, in order) with these results.
func round_of(ids: Array, wanted: Array) -> bool:
	hold()
	var made: int=window._series.rolls
	roll(seed_for(ids,wanted))
	await frames()
	return check(window.running() and window._series.rolls==made+ids.size(),"a round rolled its %d items and the series still runs" % ids.size())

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

## The level an item reads in the bag list and in the pick list.
func level_texts(id: String) -> Array:
	var read: Array=[]
	for at: int in window._candidates.size():
		if str(window._candidates[at].target_id)==id:read.append(cell_text(window._lines[at/4],str(window._lines[at/4].prefix)+WINDOW.SET_SLOTS[at%4]+"/Text_Amount"))
	read.append(cell_text(window._pick_scenes[window.picked().find(id)],"Text_Amount"))
	return read

func cell_text(cell: Dictionary, suffix: String) -> String:
	var located: Dictionary=NamedTree.locate(cell.scene,cell.out,suffix)
	return located.player.source_nodes[located.offset].get_meta("source_text").source_lines[0]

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
