extends "res://tests/enchant_single_after_multi_main_test.gd"
## Only the scroll the player chose is spent (user question 2026-12-24 about
## normal and blessed scrolls). Actual Main with the pack and real touches on
## the original window: 무기 / 갑옷 마법 주문서 #137, #138 and their 각인 #6401,
## #6411, each normal, blessed and cursed, all twelve held at once, first as
## name balances (old saves), then as native stacks. Every roll must take one of
## the chosen scroll and none of the other eleven, change only the chosen item
## and give exactly what the original leap table gives for the seeded draw:
## normal +1, blessed +1 / +2 / +3. A cursed native stack takes one level, by
## the short banner and, from the level the original shows the result screen, by
## that screen, closed with a touch; a cursed name balance is refused and kept.
const ARMOR: int=2872
## scroll id -> the item it enchants.
const TARGETS: Dictionary={137:WEAPON,6401:WEAPON,138:ARMOR,6411:ARMOR}
const BLESSINGS: Dictionary={1:"일반",2:"축복",3:"저주"}
const HELD: int=9
## A level whose roll opens the result screen (weapons from +6, armour from +4).
const SCREEN_LEVEL: Dictionary={WEAPON:7,ARMOR:5}
## "id:bless" -> the bag name.
var names: Dictionary={}
## A seed whose draw gives a blessed scroll +1, +2 and +3.
var seeds: Dictionary={}

func run() -> void:
	if PRESENCE.absent(self,"ENCHANT_SCROLL_SPENDS_CHOSEN_RESULT","the original enchant window on actual Main"):return
	await original()
	print("ENCHANT_SCROLL_SPENDS_CHOSEN_RESULT ",JSON.stringify({"checks":checks,"failures":failures,"evidence":evidence}))
	quit(0 if failures.is_empty() else 1)

func original() -> void:
	root.size=Vector2i(2000,897)
	world=load("res://Main.tscn").instantiate()
	root.add_child(world)
	current_scene=world
	if not check(QA.enter_game(world),"Main class selection"):return
	await QA.wait_for_aden_source(self,world)
	world.set_process(false)
	world.field_population.set_process(false)
	world.player.set_physics_process(false)
	world.save_timer=-100000
	world.gold=100000000
	for id: int in TARGETS:
		var normal: String=str(world._catalog_item_from_source_id("m523:item:%d" % id).get("name",""))
		var blessed: Dictionary=world._catalog_item_from_source_id("m523:item:%d:bless:2" % id)
		check(not normal.is_empty() and str(blessed.get("name",""))==normal+" · 축복" and int(blessed.get("source_bless_raw",0))==2,"#%d: normal and blessed are two catalog items: %s" % [id,str(blessed.get("name",""))])
		names["%d:1" % id]=normal
		names["%d:2" % id]=normal+" · 축복"
		names["%d:3" % id]=normal+" · 저주"
	check(names.values().all(func(name: String) -> bool:return names.values().count(name)==1),"twelve different scrolls: "+str(names))
	for value: int in range(1,200):
		var gain: int=leap_for(value,[[1,333334],[2,333333],[3,333333]])
		if not seeds.has(gain):seeds[gain]=value
		if seeds.size()==3:break
	if not check(seeds.size()==3,"seeds for +1, +2 and +3: "+str(seeds)):return
	var started: int=Time.get_ticks_msec()
	for native: bool in [false,true]:
		await phase(native)
	evidence["rolls_ms"]=Time.get_ticks_msec()-started
	world.queue_free()
	await frames()

## What the roll of world.gd draws for `value`: the success roll, then the leap.
func leap_for(value: int, leaps: Array) -> int:
	var dice:=RandomNumberGenerator.new()
	dice.seed=value
	dice.randf_range(0.0,100.0)
	var leap: int=dice.randi_range(0,999999)
	for row: Array in leaps:
		leap-=int(row[1])
		if leap<0:return int(row[0])
	return -1

## Units of every one of the twelve scrolls: [bag count, units in native stacks].
func twelve() -> Dictionary:
	var result: Dictionary={}
	for key: String in names:result[key]=[int(world.inventory.get(names[key],0)),0]
	for uid: String in world.item_instances:
		var entry: Dictionary=world.item_instances[uid]
		var key: Variant=names.find_key(str(entry.get("name","")))
		if key!=null and entry.has(STACK.QUANTITY):result[key][1]+=int(entry[STACK.QUANTITY])
	return result

func item_levels() -> Dictionary:
	var result: Dictionary={}
	for uid: String in world.item_instances:
		if int(world.item_instances[uid].get("record",{}).get("source_item_class_id",0)) in [WEAPON,ARMOR]:result[uid]=int(world.item_instances[uid].get("level",0))
	return result

## Everything a roll may change: the scrolls, the rest of the bag, the levels.
func state_now() -> Dictionary:
	var rest: Dictionary=world.inventory.duplicate()
	for name: String in names.values():rest.erase(name)
	return {"scrolls":twelve(),"rest":rest,"levels":item_levels()}

func phase(native: bool) -> void:
	var label: String="native" if native else "name"
	for name: String in names.values():world.inventory.erase(name)
	world._sync_item_instances()
	var grant: Array=[{"item_class_id":WEAPON,"amount":14,"bless_raw":1,"enchant":0},{"item_class_id":ARMOR,"amount":14,"bless_raw":1,"enchant":0}]
	if native:
		for item: int in SCREEN_LEVEL:grant.append({"item_class_id":item,"amount":2,"bless_raw":1,"enchant":SCREEN_LEVEL[item]})
	for key: String in names:
		if native:grant.append({"item_class_id":int(key.get_slice(":",0)),"amount":HELD,"bless_raw":int(key.get_slice(":",1)),"enchant":0})
		else:world.inventory[names[key]]=HELD
	if not check(SUPPLY.commit(world,grant,{"kind":"twilight_debug_catalog","initial_level_origin":"twilight_debug_default_zero"}),label+": supplied"):return
	await frames(6)
	var full: Dictionary=twelve()
	check(full.values().all(func(row: Array) -> bool:return row==[HELD,HELD if native else 0]),label+": nine of each of the twelve scrolls: "+str(full))
	for id: int in TARGETS:
		for bless: int in [1,2]:
			await scroll_rolls(id,bless,native)
	for id: int in TARGETS:
		if native:await cursed_stack(id)
		else:await cursed_name(id)
	evidence[label]=twelve()
	var spent: Dictionary={}
	for key: String in names:spent[key]=HELD-int(twelve()[key][0])
	var expected: Dictionary={}
	for key: String in names:expected[key]=[0,3,3,2 if native else 0][int(key.get_slice(":",1))]
	check(spent==expected,label+": in the end each scroll is short of its own rolls only: "+str(spent))

func open_scroll(key: String) -> bool:
	if window!=null and window.is_open():
		window._close_requested()
		await frames(5)
	var reference: String=names[key]
	for uid: String in world.item_instances:
		if str(world.item_instances[uid].get("name",""))==names[key] and world.item_instances[uid].has(STACK.QUANTITY):reference=names[key]+"@@@"+uid
	var before: Dictionary=state_now()
	world._on_inventory_item_activated(reference)
	await frames(12)
	window=world.hud.original_main_ui_controller.enchant_window()
	check(state_now()==before,key+": opening spends nothing")
	return window!=null and window.is_open()

## The first listed item `id` enchants at a level the roll wants.
func target(id: int, lowest: int, highest: int) -> String:
	for row: Dictionary in window._candidates:
		var uid: String=str(row.target_id).get_slice("@@@",1)
		if int(row.level)>=lowest and int(row.level)<=highest and int(world.item_instances.get(uid,{}).get("record",{}).get("source_item_class_id",0))==TARGETS[id]:return str(row.target_id)
	return ""

## One roll by touches. Everything but one chosen scroll and the item's level
## must be as before.
func roll_once(key: String, aim: String, gain: int, seed_value: int, screen: bool) -> void:
	var label: String="%s %+d" % [names[key],gain]
	if not check(not aim.is_empty(),label+": an item is listed"):return
	await slot(aim,label)
	check(window.selected()==aim and window.scroll_name()==names[key],label+": the item and the scroll are chosen: "+window.scroll_name())
	var native: bool=twelve()[key][1]>0
	var uid: String=aim.get_slice("@@@",1)
	var before: Dictionary=state_now()
	world.rng.seed=seed_value
	await tap(START,label+" 강화 시작")
	var wanted: Dictionary=before.duplicate(true)
	wanted.scrolls[key][0]-=1
	if native:wanted.scrolls[key][1]-=1
	wanted.levels[uid]+=gain
	var now: Dictionary=state_now()
	check(now.scrolls==wanted.scrolls,"%s: one of the chosen scroll and no other is spent: %s from %s" % [label,str(now.scrolls),str(before.scrolls)])
	check(now.levels==wanted.levels,"%s: only the chosen item changes, +%d to +%d" % [label,before.levels[uid],int(now.levels.get(uid,-1))])
	check(now.rest==wanted.rest,label+": the rest of the bag stays")
	if screen:
		for i: int in 1200:
			if window.result_screen()!=null and window.result_screen().is_open():break
			await process_frame
		check(window.result_screen()!=null and window.result_screen().is_open(),label+": the result screen opens")
	await settle(label)

## Waits for the streak and leaves the result screen with real touches. The short
## banner after it takes no touch, so the next roll may follow at once.
func settle(label: String) -> void:
	for i: int in 1200:
		if not window.is_presenting():break
		if window.result_screen()!=null and window.result_screen().is_open():await touch(Vector2(1000,450))
		else:await process_frame
	check(not window.is_presenting(),label+": the result can be left")
	await preload("res://tests/support/touch_calm.gd").wait(self)

func scroll_rolls(id: int, bless: int, native: bool) -> void:
	var key: String="%d:%d" % [id,bless]
	check(world._quickslot_item_supported(names[key]),names[key]+" may go on a quick slot")
	if not check(await open_scroll(key),names[key]+" opens the enchant window"):return
	for want: int in [1,2,3]:
		var aim: String=target(id,0,0)
		if not check(not aim.is_empty(),names[key]+": a +0 item is listed"):return
		var record: Dictionary=world.item_instances[aim.get_slice("@@@",1)].record
		var stock: Dictionary=world._enhancement_stock(names[key],1)
		var rule: Dictionary=world._source_enhancement_rule(record,0,world._scroll_mode(names[key]),names[key],world.item_instances[aim.get_slice("@@@",1)],stock.proof.record if stock.get("ok",false) else {})
		var leaps: Array=rule.get("leaps",[]).map(func(row: Dictionary) -> Array:return [int(row.gain),int(row.probability)])
		check(float(rule.get("success",0))==100.0 and leaps==([[1,1000000]] if bless==1 else [[1,333334],[2,333333],[3,333333]]),"%s: the original leaps: %s" % [names[key],str(leaps)])
		# The same three draws for both: the normal scroll stays at +1.
		await roll_once(key,aim,1 if bless==1 else want,seeds[want],false)

func cursed_stack(id: int) -> void:
	var key: String="%d:3" % id
	if not check(await open_scroll(key),names[key]+" opens the enchant window"):return
	await roll_once(key,target(id,1,3),-1,seeds[1],false)
	var high: int=SCREEN_LEVEL[TARGETS[id]]
	await roll_once(key,target(id,high,high),-1,seeds[1],true)

## A cursed name balance has no catalog row and no use: refused and kept.
func cursed_name(id: int) -> void:
	var key: String="%d:3" % id
	check(world._find_catalog_item_record(names[key]).is_empty() and not world._quickslot_item_supported(names[key]),names[key]+": no catalog item, no quick slot")
	var before: Dictionary=state_now()
	world.hud.message_label.text=""
	var opened: bool=await open_scroll(key)
	check(not opened and world.hud.message_label.text==world.UNLINKED_BLESS_STACK_REASON,names[key]+": refused with the reason: "+world.hud.message_label.text)
	for uid: String in before.levels:
		if before.levels[uid]<2 or int(world.item_instances[uid].record.source_item_class_id)!=TARGETS[id]:continue
		world._attempt_enhancement(names[key],str(world.item_instances[uid].name)+"@@@"+uid)
		await frames(3)
		break
	check(state_now()==before,names[key]+": a direct roll spends and changes nothing either")
