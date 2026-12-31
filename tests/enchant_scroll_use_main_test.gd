extends "res://tests/enchant_multi_original_screen_main_test.gd"
## 다중 강화 개별 사용 / 일괄 사용 (Enchant_Inventory Nd_UseBtn, NC 2023-03-22) and
## the scroll list order. With the original pack on actual Main at 2000x897:
## 갑옷 마법 주문서 비각인 ×3, 각인 ×2, 축복 ×2 and 장신구 ×4 are held (every
## 이벤트 강화 주문서 is a retired item here).
##  - the list runs 이벤트 > 각인 > 비각인; each opening starts with 개별 사용;
##  - 개별 사용 counts and uses the chosen stack only and refuses what it lacks;
##  - 일괄 사용 counts the five of the same use (not 축복, not 장신구), uses 각인,
##    then 비각인, one per roll, each on disk before the next; the fee
##    is the same; 중지 in the middle leaves the rest of every stack.
## Without the pack: the order rule of the names only.
const USE=preload("res://scripts/enhancement_scroll_use.gd")
const CLOAK: int=2872
var stacks: Dictionary={}

func run() -> void:
	check(USE.rank("갑옷 마법 주문서 (이벤트)")==0 and USE.rank("갑옷 마법 주문서(이벤트)")==0 and USE.rank("갑옷 마법 주문서 (각인)")==1 and USE.rank("갑옷 마법 주문서")==2,"이벤트 > 각인 > 비각인")
	if PRESENCE.definitions() and not OS.get_environment("TWILIGHT_SOURCE_UI").is_empty():await original()
	print("ENCHANT_SCROLL_USE_RESULT ",JSON.stringify(PRESENCE.partial({"checks":checks,"failures":failures,"evidence":evidence},pack_ran,"개별/일괄 사용 on actual Main")))
	quit(0 if failures.is_empty() else 1)

func original() -> void:
	root.size=Vector2i(2000,897)
	world=load("res://Main.tscn").instantiate()
	root.add_child(world)
	current_scene=world
	check(QA.enter_game(world),"Main class selection")
	await QA.wait_for_aden_source(self,world)
	world.save_timer=-100000
	world.player.set_physics_process(false)
	world.gold=9000000
	if not check(SUPPLY.commit(world,[{"item_class_id":CLOAK,"amount":9,"bless_raw":1,"enchant":0},{"item_class_id":138,"amount":3,"bless_raw":1,"enchant":0},
			{"item_class_id":6411,"amount":2,"bless_raw":1,"enchant":0},{"item_class_id":138,"amount":2,"bless_raw":2,"enchant":0},{"item_class_id":SCROLL,"amount":4,"bless_raw":1,"enchant":0}],{"kind":"qa_scroll_use"}),"supply"):return
	for uid: String in world.item_instances:
		var proof: Dictionary=STACK.proof(world,uid)
		var id: int=int(proof.get("record",{}).get("source_item_class_id",0))
		if id in [138,6411,SCROLL]:stacks["%d:%d" % [id,int(proof.receipt.bless_raw)]]=[str(proof.record.name),uid]
	if not check(stacks.size()==4,"four stacks: "+str(stacks.keys())):return
	pack_ran=true
	await use("138:1")
	window=world.hud.original_main_ui_controller.enchant_window()
	if not check(window!=null and window.is_open() and window.has_method("_set_use_all"),"다중 has 개별 / 일괄 사용"):return
	window._set_multi(true)
	window._set_tab("scroll")
	await no_overlap("30 개별")
	var listed: Array=window._listing(world.hud).map(func(row: Dictionary) -> String: return str(row.name))
	var ranks: Array=listed.map(func(name: String) -> int: return USE.rank(name))
	var ordered: Array=ranks.duplicate()
	ordered.sort()
	check(ranks==ordered and listed.find(stacks["6411:1"][0])<listed.find(stacks["138:1"][0]),"the list runs 이벤트 > 각인 > 비각인: "+str(listed))
	check(not window.use_all and shown("Nd_UseBtn/Nd_Use/Btn_On") and shown("Nd_UseBtn/Nd_UseAll/Btn_Off"),"개별 사용 is on at first")
	# 개별 사용: three scrolls, five items.
	for id: String in window._candidates.slice(0,5).map(func(row: Dictionary) -> String: return str(row.target_id)):window._toggle_pick(id)
	window._set_goal(1)
	check(window._scrolls_held()==3 and window.scrolls_needed()==5,"개별 사용 counts the chosen stack: %d for %d" % [window._scrolls_held(),window.scrolls_needed()])
	check(str(window._multi_requested().get("refused",""))=="scroll","개별 사용: three scrolls do not start five rolls")
	window._set_use_all(true)
	await no_overlap("31 일괄")
	check(shown("Nd_UseBtn/Nd_UseAll/Btn_On") and window._scrolls_held()==5 and window.picked().size()==5,"일괄 사용 counts the five of the same use and keeps the picks: %d" % window._scrolls_held())
	check(window._pool.map(func(row: Dictionary) -> String: return str(row.instance_id))==[stacks["6411:1"][1],stacks["138:1"][1]],"각인, 비각인 in this order; 축복 and 장신구 are not taken")
	var gold: int=world.gold
	var fee: int=int(window.series_quote().cost)
	# One item, then three: 각인 goes first, then 비각인.
	var picks: Array=window.picked().duplicate()
	var left: Array=[]
	for ids: Array in [picks.slice(0,1),picks.slice(1,4)]:
		# 강화 시작 rests for a moment after a series has ended.
		await preload("res://tests/support/touch_calm.gd").wait(self)
		window._reset_multi()
		for id: String in ids:window._toggle_pick(id)
		window._set_goal(1)
		window._multi_requested()
		if not check(window.running(),"일괄 사용 starts"):return
		hold()
		roll(lucky)
		await frames(10)
		check(not window.running() and int(window.last_series.rolls)==ids.size() and str(window.last_series.stop)=="" and ids.all(func(id: String) -> bool: return world._item_instance_level(id.get_slice("@@@",1),"")==1),"one round takes the %d picked to the goal: %s" % [ids.size(),str(window.last_series)])
		var saved: Dictionary=JSON.parse_string(FileAccess.get_file_as_string(world.save_path()))
		check(counts(saved.item_instances)==counts(world.item_instances),"every stack is on disk after the round")
		left.append(counts(world.item_instances))
		window.end_presentation()
	check(left==[[1,3],[0,1]],"one scroll per roll, 각인 then 비각인 within a round: "+str(left))
	check(gold-world.gold==4*fee/5,"the fee is the single roll's: %d" % (gold-world.gold))
	check(count_of("138:2")==2 and count_of("226992:1")==4,"축복 and 장신구 scrolls are untouched")
	check(window.is_open() and window.multi and window.scroll_name()==stacks["138:1"][0],"the window goes on with the stack that is left: "+window.scroll_name())
	# The next opening is 개별 사용 again.
	window._close_requested()
	await frames()
	await use("138:1")
	window=world.hud.original_main_ui_controller.enchant_window()
	check(not window.use_all,"a new opening starts with 개별 사용")
	await locked_stacks()
	world.queue_free()
	await frames()

## 일괄 사용 with the 각인 stack locked: it is neither counted nor used, and the
## rolls go on with the unlocked 비각인 stack. Once with a stack that has its
## receipt, once with a name-only balance (old saves, 테스트 지급).
func locked_stacks() -> void:
	var engraved: String=stacks["6411:1"][0]
	for name_only: bool in [true,false]:
		var label: String="name-only" if name_only else "receipted"
		window._close_requested()
		await frames()
		if name_only:
			world.inventory[engraved]=int(world.inventory.get(engraved,0))+2
			await refused_first(engraved)
		else:
			world.ui_preferences.item_locks.erase(engraved)
			world.inventory.erase(engraved)
			if not check(SUPPLY.commit(world,[{"item_class_id":6411,"amount":2,"bless_raw":1,"enchant":0}],{"kind":"qa_scroll_lock"}),"engraved supply"):return
		if not check(SUPPLY.commit(world,[{"item_class_id":138,"amount":3,"bless_raw":1,"enchant":0}],{"kind":"qa_scroll_lock_%s" % label}),"plain supply"):return
		for uid: String in world.item_instances:
			var id: int=int(STACK.proof(world,uid).get("record",{}).get("source_item_class_id",0))
			if id==6411 or (id==138 and int(STACK.proof(world,uid).receipt.bless_raw)==1):stacks["%d:1" % id][1]=uid
		var reference: String=engraved if name_only else engraved+"@@@"+str(stacks["6411:1"][1])
		world.ui_preferences.item_locks[reference]=true
		await use("138:1")
		window=world.hud.original_main_ui_controller.enchant_window()
		window._set_multi(true)
		window._set_use_all(true)
		var held: int=count_of("138:1")
		check(window._scrolls_held()==held,"%s: the locked 각인 stack is not counted: %d of %d" % [label,window._scrolls_held(),held])
		check(not window._pool.any(func(row: Dictionary) -> bool: return str(row.name)==engraved),label+": nor listed for use")
		window._set_tab("equip")
		var fresh: Array=window._candidates.filter(func(row: Dictionary) -> bool: return world._item_instance_level(str(row.target_id).get_slice("@@@",1),"")==0).slice(0,2)
		for row: Dictionary in fresh:window._toggle_pick(str(row.target_id))
		window._set_goal(1)
		check(fresh.size()==2 and fresh.all(func(row: Dictionary) -> bool: return row.target_id in window.picked()),label+": two fresh items are picked")
		await preload("res://tests/support/touch_calm.gd").wait(self)
		var before: int=int(world.inventory.get(engraved,0))
		window._multi_requested()
		hold()
		for ignored: int in 6:
			if window.running():roll(lucky)
		var ended: String="" if window.running() else str(window.last_series.stop)
		var rolls: int=int(window._series.rolls) if window.running() else int(window.last_series.rolls)
		if window.running():window._stop_series()
		await frames(10)
		check(rolls==2 and ended=="","%s: both rolls ran on the unlocked stack: %d, stop '%s'" % [label,rolls,ended])
		check(int(world.inventory.get(engraved,0))==before and before==2,"%s: the locked stack is whole: %d" % [label,int(world.inventory.get(engraved,0))])
		check(count_of("138:1")==held-2,"%s: two 비각인 scrolls were used: %d of %d" % [label,held-count_of("138:1"),held])

## Rolls the world refuses (here: the scroll is locked after 강화 시작): the
## round ends the series by itself.
func refused_first(engraved: String) -> void:
	world._on_inventory_item_activated(engraved)
	await frames(12)
	window=world.hud.original_main_ui_controller.enchant_window()
	window._set_multi(true)
	window._set_tab("equip")
	for row: Dictionary in window._candidates.filter(func(value: Dictionary) -> bool: return int(value.get("level",0))==0).slice(0,2):window._toggle_pick(str(row.target_id))
	await preload("res://tests/support/touch_calm.gd").wait(self)
	window._set_goal(1)
	window._multi_requested()
	if not check(window.running(),"개별 사용 runs on the name-only stack"):return
	world.ui_preferences.item_locks[engraved]=true
	hold()
	roll(lucky)
	check(not window.running() and str(window.last_series.stop)=="refused" and int(world.inventory.get(engraved,0))==2,"two refusals end the series and take no scroll")
	if window.running():window._stop_series()
	window._close_requested()
	await frames(10)

func use(key: String) -> void:
	world._on_inventory_item_activated(str(stacks[key][0])+"@@@"+str(stacks[key][1]))
	await frames(12)

func count_of(key: String) -> int:
	return int(world.item_instances.get(stacks[key][1],{}).get(STACK.QUANTITY,0))

func counts(items: Dictionary) -> Array:
	return ["6411:1","138:1"].map(func(key: String) -> int: return int(items.get(stacks[key][1],{}).get(STACK.QUANTITY,0)))
