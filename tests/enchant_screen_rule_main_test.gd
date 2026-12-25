extends "res://tests/enchant_multi_original_screen_main_test.gd"
## When a roll opens the full 강화 결과 screen (user 2026-12-22 "강화할때 화면
## 넘어가는거 원본규칙대로해 지금 저강화에서도 너무 많이 뜨고").
## Original: ItemEnchantProbabilityGroup.ShowEnchnatEffectLevel; below it the
## enchant window's own banner. With the 523 tables: every group and level, and
## IsMultiEnchantUse of every scroll. With the UI pack, actual Main by the
## start button: 반지 +0 success / 소실 (banner, log, 가루, nothing selected),
## +4 (full screen), 저주 and 속성 scrolls, 축소 연출, a second tap under the
## streak, 오림 refused in 다중, 다중 below and from the screen level.
const RULE=preload("res://scripts/enhancement_screen_rule.gd")
const WEAPON: int=423
const CURSED: int=137
const ORIM: int=227002
const FIRE: int=2731
var names: Dictionary={}

func run() -> void:
	fallback()
	if PRESENCE.definitions():tables()
	if PRESENCE.definitions() and not OS.get_environment("TWILIGHT_SOURCE_UI").is_empty():await original()
	print("ENCHANT_SCREEN_RULE_RESULT ",JSON.stringify(PRESENCE.partial({"checks":checks,"failures":failures,"evidence":evidence},pack_ran,"original 강화 결과 rule on actual Main")))
	quit(0 if failures.is_empty() else 1)

func fallback() -> void:
	if not check(RULE.new().has_method("shows_screen"),"the result-screen rule is there"):return
	var safe: Dictionary={"safe_level":6,"success":100.0}
	check(not RULE.shows_screen("success",5,6,safe) and RULE.shows_screen("destroy",5,0,safe) and RULE.shows_screen("success",6,7,safe),"no original group: TWILIGHT's earlier rule")
	check(RULE.multi_usable(0),"a scroll without an original item may be used in 다중")

func tables() -> void:
	if not RULE.new().has_method("shows_screen"):return
	var wrong: Array=[]
	var groups: Array=DEF.rows("ItemEnchantProbabilityGroup")
	for group: Dictionary in groups:
		var from: int=int(group.ShowEnchnatEffectLevel)
		for level: int in 21:
			for result: String in ["success","maintain","decrease","destroy"]:
				if RULE.shows_screen(result,level,level+1 if result=="success" else 0,{"group":int(group.ID),"safe_level":0,"success":50.0})!=(level>=from):wrong.append([group.ID,level,result])
	check(groups.size()==91 and wrong.is_empty(),"every one of the %d groups shows the screen from its own level: %s" % [groups.size(),str(wrong)])
	var expected: Dictionary={1:6,2:4,6:6,7:0,32:4,51:10,632:4,952:5}
	for id: int in expected:check(int(DEF.row("ItemEnchantProbabilityGroup",id).ShowEnchnatEffectLevel)==expected[id],"group %d: %d" % [id,expected[id]])
	var scrolls: Dictionary={}
	for link: Dictionary in DEF.rows("ItemBonus"):
		var bonus: Dictionary=DEF.row("Bonus",int(link.BonusID))
		if int(bonus.get("BonusTypeID",0)) in [2022,8352]:
			var group: Dictionary=DEF.row("ItemEnchantScrollGroup",int(bonus.Value))
			if not group.is_empty():scrolls[int(link.ItemClassID)]=bool(scrolls.get(int(link.ItemClassID),true)) and bool(group.IsMultiEnchantUse)
	wrong=[]
	for id: int in scrolls:
		if RULE.multi_usable(id)!=scrolls[id]:wrong.append(id)
	evidence["scrolls"]=[scrolls.size(),scrolls.values().count(true)]
	check(scrolls.size()>100 and wrong.is_empty() and RULE.multi_usable(138) and not RULE.multi_usable(1184) and not RULE.multi_usable(ORIM),"다중 takes the IsMultiEnchantUse scrolls only: "+str(wrong))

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
	world.gold=90000000
	if not check(SUPPLY.commit(world,[{"item_class_id":RING,"amount":8,"bless_raw":1,"enchant":0},{"item_class_id":RING,"amount":4,"bless_raw":1,"enchant":4},
			{"item_class_id":WEAPON,"amount":2,"bless_raw":1,"enchant":2},{"item_class_id":SCROLL,"amount":60,"bless_raw":1,"enchant":0},
			{"item_class_id":ORIM,"amount":5,"bless_raw":1,"enchant":0},{"item_class_id":CURSED,"amount":5,"bless_raw":3,"enchant":0},{"item_class_id":FIRE,"amount":5,"bless_raw":1,"enchant":0}],{"kind":"qa_enchant_screen_rule"}),"supply"):return
	for uid: String in world.item_instances:
		var proof: Dictionary=STACK.proof(world,uid)
		if int(proof.get("record",{}).get("source_item_class_id",0)) in [SCROLL,ORIM,CURSED,FIRE]:names[int(proof.record.source_item_class_id)]=[str(proof.record.name),uid]
	pack_ran=true
	await use(SCROLL)
	window=world.hud.original_main_ui_controller.enchant_window()
	if not check(window!=null and window.is_open() and window.has_method("present_banner"),"the window has the in-window banner"):return
	await single()
	await multi_page()
	await others()
	still_unhurt("강화 결과 화면")
	world.queue_free()
	await frames()

func use(id: int) -> void:
	world._on_inventory_item_activated(str(names[id][0])+"@@@"+str(names[id][1]))
	await frames(12)
	scroll=str(names[id][0])

func at(level: int) -> Array:
	return window._candidates.filter(func(row: Dictionary) -> bool: return int(row.level)==level).map(func(row: Dictionary) -> String: return str(row.target_id))

func press(target: String, percent: float) -> void:
	window.select_target(target)
	await frames()
	world.rng.seed=_seed(percent)
	window._enchant_requested()

func beam_over() -> void:
	for i: int in 1200:
		if not window.is_presenting() or window.result_screen().is_open():break
		await process_frame

func single() -> void:
	var screen: RefCounted=window.result_screen()
	var target: String=at(0)[0]
	var left: int=int(world.inventory[scroll])
	await press(target,1.0)
	check(window.is_presenting() and not world.hud.message_label.text.contains("강화 성공"),"the streak plays first and the result is not told yet")
	window._enchant_requested()
	check(int(world.inventory[scroll])==left-1,"a second tap under the streak rolls nothing")
	await beam_over()
	check(not screen.is_open() and not window.is_presenting() and window.banner_text()=="강화에 성공하였습니다." and shown("Enchant_Popup_Message") and not shown("Nd_Common/Tab"),"반지 +0 success: the banner in the window, no screen, no touch asked: "+window.banner_text())
	await create_timer(0.6).timeout
	await shot("20")
	check(world.hud.message_label.text.contains("강화 성공"),"the message comes with the banner: "+world.hud.message_label.text)
	check(ring_level(target)==1 and window.selected()==target,"the item stays selected")
	world.rng.seed=_seed(1.0)
	window._enchant_requested()
	check(int(world.inventory[scroll])==left-2 and window.is_presenting(),"the next 강화 시작 needs no wait for the banner")
	await beam_over()
	await create_timer(WINDOW.BANNER_SECONDS+0.3).timeout
	check(window.banner_text().is_empty() and shown("Nd_Common/Tab") and not shown("Enchant_Popup_Message"),"the banner leaves by itself and the tabs are back")
	# 소실 below the level.
	target=at(0)[0]
	await press(target,99.6)
	await beam_over()
	check(ring_level(target)==-1 and not screen.is_open() and window.banner_text()=="강화에 실패하여 장비가 증발했습니다.","반지 +0 소실: the banner says so: "+window.banner_text())
	await create_timer(0.6).timeout
	await shot("21")
	check(world.hud.message_label.text.contains("소실") and world.hud.message_label.text.contains("축복의 가루"),"the message names the 소실 and the 가루: "+world.hud.message_label.text)
	left=int(world.inventory[scroll])
	check(window.selected().is_empty(),"nothing is selected after a 소실")
	window._enchant_requested()
	check(int(world.inventory[scroll])==left,"so another tap rolls no other item")
	# 축소 연출: no streak.
	world.presentation_settings["reduced_motion"]=true
	await press(at(0)[0],1.0)
	await frames(2)
	check(not window.is_presenting() and window.banner_text()=="강화에 성공하였습니다." and shown("Enchant_Popup_Message"),"축소 연출: the banner at once")
	await create_timer(WINDOW.BANNER_SECONDS+0.3).timeout
	await press(at(4)[0],1.0)
	await frames(2)
	var stats: Array=screen.result.get("shown_rows",[]).slice(1)
	check(screen.is_open() and not stats.is_empty() and stats.any(func(row: Dictionary) -> bool:return str(row.now)!=str(row.next)),"축소 연출: the screen has the new stats: "+str(stats))
	await shot("24")
	window.end_presentation()
	world.presentation_settings["reduced_motion"]=false
	await create_timer(WINDOW.BANNER_SECONDS+0.3).timeout
	# From the level on.
	await chance_box()
	for percent: float in [1.0,99.6]:
		var before: int=world.hud.log_history.size()
		world.hud.message_label.text=""
		await press(at(4)[0],percent)
		check(world.hud.log_history.size()==before and world.hud.message_label.text.is_empty(),"nothing tells the result under the streak: %s %s" % [world.hud.log_history.slice(before),world.hud.message_label.text])
		await beam_over()
		check(screen.is_open() and window.banner_text().is_empty(),"반지 +4: the full screen (%s)" % screen.result.get("outcome",""))
		await frames()
		check(world.hud.log_history.slice(before).any(func(line: String) -> bool:return line.contains("강화")),"the log follows the shown result: "+str(world.hud.log_history.slice(before)))
		if percent>50.0:check(world.hud.message_label.text.contains("축복의 가루"),"then the 가루 is told: "+world.hud.message_label.text)
		await shot("22_%d" % int(percent))
		window.end_presentation()
		await frames()

## 강화 확률: the client's sentence in its message box with the one 확인.
func chance_box() -> void:
	window.select_target(at(4)[0])
	await frames()
	var state: int=world.rng.state
	await tap_button("_probability")
	check(window.confirming() and str(window._confirm.get("notice","")).contains("강화 성공 확률은") and button_of("_confirm_cancel")!=null,"the box with the chance: "+str(window._confirm))
	await shot("23")
	await tap_button("_confirm_cancel")
	check(not window.confirming() and world.rng.state==state and window.selected()==at(4)[0],"확인 closes it and nothing is rolled")

func button_of(method: String, node: Node=null) -> Control:
	if node==null:node=window._scene
	if node is CanvasItem and not node.is_visible_in_tree():return null
	if node.has_meta("source_button"):
		var source: Variant=node.get_meta("source_button")
		if is_instance_valid(source) and source._activation.is_valid() and str(source._activation.get_method())==method and source._input_available():return source._input_area
	for child: Node in node.get_children():
		var found: Control=button_of(method,child)
		if found!=null:return found
	return null

func tap_button(method: String) -> void:
	var target: Control=button_of(method)
	if not check(target!=null,method+" is on the screen"):return
	for pressed: bool in [true,false]:
		var event:=InputEventScreenTouch.new()
		event.pressed=pressed
		event.position=target.get_global_transform_with_canvas()*(target.size*0.5)
		root.push_input(event,true)
		await process_frame
	await frames()

func multi_page() -> void:
	var screen: RefCounted=window.result_screen()
	# Everything picked is at the goal: 강화 시작 is off and rolls nothing.
	window._set_multi(true)
	await frames()
	window._picked.assign([at(4)[0]])
	for goal: int in [5,4]:
		window._goal=goal
		window._restage()
		await frames()
		check(shown("Nd_Enchant/Btn_Enchant/Normal")==(goal==5) and shown("Nd_Enchant/Btn_Enchant/Disabled")==(goal==4),"+4 for +%d: 강화 시작 is %s" % [goal,"on" if goal==5 else "off"])
	var held: int=int(world.inventory[scroll])
	check(window._enchant_requested().get("goal_reached",false) and int(world.inventory[scroll])==held and window._series==null,"a tap at the goal starts no series")
	window._picked.clear()
	window._set_multi(false)
	await frames()
	for step: Array in [[0,1,false],[4,5,true]]:
		window._set_multi(true)
		window._reset_multi()
		for id: String in at(step[0]).slice(0,2):window._toggle_pick(id)
		check(window.picked().size()>=1,"다중 picks at +%d" % step[0])
		window._set_goal(step[1])
		lucky=_seed(1.0)
		await frames(3)
		var logged: int=world.hud.log_history.size()
		world.hud.message_label.text=""
		window._multi_requested()
		hold()
		while window.running():roll(lucky)
		await frames()
		check(screen.is_open()==step[2],"다중 +%d: %s" % [step[0],"one full screen at the end" if step[2] else "no full screen"])
		if step[2]:
			await frames(3)
			check(world.hud.log_history.slice(logged).any(func(line: String) -> bool:return line.contains("목표 달성")) and world.hud.message_label.text.contains("목표 달성"),"다중: the total is told with it")
		if not step[2]:check(window.banner_text().begins_with("다중 강화 완료 · 목표 달성"),"the banner counts the goals: "+window.banner_text())
		await create_timer(0.6).timeout
		await shot("22" if not step[2] else "23")
		window.end_presentation()
		await create_timer(WINDOW.BANNER_SECONDS+0.3).timeout

func others() -> void:
	var screen: RefCounted=window.result_screen()
	window._set_multi(true)
	await use(ORIM)
	check(not window.multi and world.hud.message_label.text==WINDOW.MULTI_BARRED,"오림 scroll: the 다중 page gives way to 단일 and says why: "+world.hud.message_label.text)
	window._set_multi(true)
	check(not window.multi,"다중 cannot be opened with it")
	await press(at(0)[0],99.0)
	await beam_over()
	check(not screen.is_open() and window.banner_text()=="아무일도 일어나지 않았습니다.","오림 +0 유지: banner: "+window.banner_text())
	await use(CURSED)
	var weapon: String=at(2)[0]
	await press(weapon,1.0)
	await beam_over()
	check(ring_level(weapon)==1 and not screen.is_open() and window.banner_text()=="강화에 실패하여 강화 수치가 감소했습니다.","저주 주문서 below +6: banner: "+window.banner_text())
	# 속성 강화: its own step, never read as the item's +N.
	await use(FIRE)
	weapon=str(window._candidates[0].target_id)
	for step: Array in [[1.0,"속성 강화 성공 · 화령 1단"],[99.0,"속성 강화 실패 · 화령 1단 유지"]]:
		await press(weapon,step[0])
		await beam_over()
		check(not screen.is_open() and window.banner_text()==step[1] and world.hud.message_label.text.begins_with(step[1]) and not world.hud.message_label.text.contains("+1"),"화령 scroll: "+window.banner_text()+" / "+world.hud.message_label.text)
