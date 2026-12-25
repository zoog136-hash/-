extends "res://tests/orim_result_main_test.gd"
## The six original 오림의 흔적 achievements of season 16 (QuestView 99912 …
## 99962, orim523_goals) on actual Main with the original pack at 2000x897:
##  - the goal table equals the original QuestGoal / Goal / OrimsTrail rows,
##  - real runs book exactly the goals they meet, in the save that ends them,
##    also after a refused save; a normal, lost or left run books none,
##  - old saves (hard clears, an unpaid cleared run) and damaged values,
##  - by touch: the 업적 button and its new mark, the six first in ID order with
##    their counts, the X and the back key back to the same dungeon page,
##  - the quest claim alone pays, once: 증표 800 and the two emblems are the
##    original items, their titles active; the box 231362 and the scroll 232352
##    are "(이벤트)" items the user took out of the game (2026-12-02,
##    item_label_exclusions523): neither given nor shown, nothing held back,
##  - without the quests or the window the button is not offered.
## Without the pack: the rules of the record on made-up runs.
## -- --capture-dir=<dir> saves screenshots (never commit them).
const MARK := "ORIM_ACHIEVEMENTS_RESULT"
const G=preload("res://scripts/orim523/orim523_goals.gd")
const QUEST=preload("res://scripts/ui/original_ui/source_main_quest_window.gd")
const BACK=preload("res://scripts/ui/back_key.gd")
const BUTTON: String=PAGE.P_ORIM+"Nd_Achievement/Button"
const NEW: String=BUTTON+"/Nd_Orim/Nd_New"
const TOKEN := 226862
const BOX := 231362
const SCROLL := 232352
const UNPAID_BOX := "오림의 장신구 마법 주문서 상자 (이벤트) 3개 아이템을 획득할 수 없습니다."
const UNPAID_SCROLL := "오림의 장신구 마법 주문서 (이벤트) 1개 아이템을 획득할 수 없습니다."

class Holder extends RefCounted:
	var quest_service: Variant
	var dungeon_play: Variant
	var dungeon_extras523: Variant

class Claims extends RefCounted:
	var claimed: Dictionary={}

class Ledger extends RefCounted:
	var state: Dictionary={}

func run() -> void:
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--capture-dir="):capture_dir=arg.trim_prefix("--capture-dir=")
	root.size=Vector2i(2000,897)
	record_rules()
	if PRESENCE.definitions():
		tables()
		w=load("res://Main.tscn").instantiate()
		root.add_child(w);current_scene=w
		w.save_timer=-100000
		await frames()
		if ck(QA.enter_game(w),"actual Main enters"):
			h=w.hud;play=w.dungeon_play
			await QA.wait_for_aden_source(self,w)
			controller=h.original_main_ui_controller
			w.level=85;w.rng.seed=523
			if ck(w.current523_aden_source_active() and w.source_dungeons.load_configured().get("ok",false),"original field and dungeon data"):
				pack_ran=true
				await session()
		play=null;h=null;controller=null
		w.queue_free();w=null
		for i: int in 8:await process_frame
		ORIM.release()
	print(MARK," ",JSON.stringify(PRESENCE.partial({"checks":checks,"failures":failures,"evidence":evidence},pack_ran,"the original 오림 achievements on actual Main")))
	quit(0 if failures.is_empty() else 1)

## --- Pack-free --------------------------------------------------------------------

func cleared(stage: int, more: Dictionary={}) -> Dictionary:
	return {"kind":"orim","status":"cleared","success":true,"stage_id":stage,"events":{},"issued":{},"orim":{"character":2,"spells":{}}}.merged(more,true)

func record_rules() -> void:
	var boss: Dictionary={"issued":{"a":{"source_id":82761},"b":{"source_id":82651}},"events":{"a":true}}
	ck(G.earned(cleared(111))==[119332] and G.earned(cleared(111,boss))==[119332,119442],"a hard clear, and its boss only when he fell")
	ck(G.earned(cleared(2)).is_empty() and G.earned({}).is_empty() and G.earned({"kind":"special","status":"cleared","success":true}).is_empty(),"nothing of a normal chapter or another dungeon")
	for change: Dictionary in [{"status":"failed"},{"success":false},{"status":"active"}]:ck(G.earned(cleared(201,boss.merged(change))).is_empty(),"nothing of a run that did not clear: "+str(change))
	ck(G.earned(cleared(201,{"orim":{"character":43,"spells":{"72":5,"401":4}}}))==[119272,119422,119542],"제온 and 에너지 볼트 Max, 폭탄 골렘 short of it")
	ck(G.earned(cleared(201,{"orim":{"character":53.0,"spells":{"72":4.0,"401":5.0}}}))==[119282,119422,119432],"메이브 and 폭탄 골렘 Max from a loaded save")
	ck(G.earned(cleared(191,{"orim":{"character":43,"spells":{"72":5,"401":5}}}))==[119412],"hero and skill count in chapter 10 하드 only")
	var old: Dictionary=cleared(111)
	old.erase("orim")
	ck(G.earned(old)==[119332],"a run from before the hero")
	var ledger: Dictionary={"active":{},"orim_goals":{"119332":true,"119342":1,"x":true,"119352":false}}
	G.restore(ledger)
	ck(ledger.orim_goals=={"119332":true},"a damaged entry goes alone")
	for wrong: Variant in ["x",7,[],null,{},{"119332":"true"}]:
		ledger={"active":{},"orim_goals":wrong}
		G.restore(ledger)
		ck(not ledger.has("orim_goals"),"a damaged record is an empty one: "+str(wrong))
	ledger={"active":cleared(121),"orim_goals":{"119332":true}}
	G.restore(ledger)
	G.restore(ledger)
	ck(ledger.orim_goals=={"119332":true,"119342":true},"an unpaid clear of an old save counts, nothing is taken away")
	var service:=PLAY.new()
	var host:=RuleWorld.new()
	service.world=host;service.rules=RuleData.new()
	var state: Dictionary=PLAY.empty_state()
	ck(not state.has(G.KEY),"a new ledger looks as before")
	state[G.KEY]="damaged"
	ck(service.valid(state).is_empty(),"a damaged record does not refuse the save")
	host.free()
	var holder:=Holder.new()
	holder.quest_service=Claims.new();holder.dungeon_play=Ledger.new();holder.dungeon_extras523=Ledger.new()
	holder.dungeon_extras523.state={"orim_clears":{"3:hard":{"at":1},"4:normal":{"at":1},"10:hard":{"at":1}}}
	holder.dungeon_play.state={"orim_goals":{"119442":true}}
	holder.quest_service.claimed={"m523:quest:99952":true}
	ck(G.GOALS.keys().filter(func(id: int) -> bool:return G.met(holder,id))==[119292,119352,119422,119442],"old hard clears, the record and done quests")
	ck(G.shown(holder,[{"ID":119352,"Amount":1,"description":"가"},{"ID":119272,"Amount":1,"description":"나"}]).map(func(row: Dictionary) -> String:return row.description)==["가 (1/1)","나 (0/1)"],"the count as the authored sample writes it")

## --- Original rows ----------------------------------------------------------------

func described(item: int) -> String:
	return str(DEF.row("DescData_Korean",int(DEF.row("ItemClass",item).DescID)).get("Description",""))

func tables() -> void:
	var found: Dictionary={}
	var one_of: Array=[]
	for id: int in G.QUESTS:
		var quest: Dictionary=DEF.row("QuestView",id)
		ck(int(quest.get("TypeID",0))==4,"%d is an achievement" % id)
		for link: Dictionary in DEF.related("QuestGoal","QuestID",id):
			var goal: Dictionary=DEF.row("Goal",int(link.GoalID))
			var target: int=int(goal.GoalClassID)
			if int(link.GoalPredicateTypeID)==11:one_of.append(int(goal.ID))
			ck(int(goal.Amount)==1,"goal %d asks for one" % int(goal.ID))
			match str(DEF.row("GoalType",int(goal.GoalTypeID)).Name):
				"OrimsTrailCharacterPlay":found[int(goal.ID)]={"hero":target}
				"TargetQuestComplete":found[int(goal.ID)]={"quest":target}
				"OrimsTrailStageClear":
					var stage: Dictionary=DEF.row("OrimsTrailStage",target)
					ck(stage.IsHard and target==101+10*int(stage.StageIndex),"goal %d: 하드 %d장" % [int(goal.ID),int(stage.StageIndex)])
					found[int(goal.ID)]={"stage":target}
				"OrimsTrailSpellGet":
					var spell: Dictionary=DEF.row("OrimsTrailSpellClass",target)
					found[int(goal.ID)]={"spell":[int(spell.SpellGroupID),int(spell.SpellLevel)]}
				"OrimsTrailNpcKill":found[int(goal.ID)]={"boss":target}
	var said: String=str(DEF.row("UIErrorTextData_Korean",1651).get("Description",""))
	ck(said==QUEST.NOT_GIVEN and UNPAID_BOX=="%s 3개 %s" % [described(BOX),said] and UNPAID_SCROLL=="%s 1개 %s" % [described(SCROLL),said],"the notice of a withheld reward: "+said)
	ck(found==G.GOALS,"every goal as in the original rows: "+str(found))
	ck(one_of==[119272,119282] and int(DEF.row("OrimsTrailConstant",203).Value)==G.FINAL_STAGE,"제온 or 메이브; the final stage")
	ck(str(DEF.row("OrimsTrailCharacter",43).Name)=="제온" and str(DEF.row("OrimsTrailCharacter",53).Name)=="메이브","the two heroes")

## --- Main -------------------------------------------------------------------------

func session() -> void:
	play.state.orim_opened=10
	await runs()
	await reloads()
	await window_by_touch()
	await rewards()
	await not_offered()

func booked() -> Array:
	var keys: Array=play.state.get(G.KEY,{}).keys()
	keys.sort()
	return keys

func on_disk() -> Array:
	var keys: Array=saved_play().get(G.KEY,{}).keys()
	keys.sort()
	return keys

func leave() -> void:
	if await result_opens("the end"):await close_result()

func runs() -> void:
	if not await enter(111) or not await kill_boss():return
	ck(booked()==["119332","119442"] and on_disk()==booked() and saved_play().active.status=="cleared","하드 1장 with its boss, in the save that ends it: "+str(on_disk()))
	await leave()
	ck(booked()==["119332","119442"] and w.dungeon_extras523.state.orim_clears.has("1:hard"),"still there once it is paid")
	if not await enter(121):return
	jump(419.8)
	await leave()
	ck(booked()==["119332","119342","119442"],"하드 2장 survived: no boss: "+str(booked()))
	if not await enter(2) or not await kill_boss():return
	await leave()
	ck(booked().size()==3,"a normal chapter books nothing")
	if not await enter(131):return
	hero().hero_hp=0
	play.finish_orim(false,int(Time.get_unix_time_from_system()))
	await leave()
	if not await enter(131):return
	await play.stop_loading()
	await leave()
	ck(booked().size()==3 and on_disk()==booked(),"neither does death nor leaving")
	# 하드 10장 as 제온 with both skills at Max, the end refused by the disk.
	if not await enter(201):return
	hero().character=43
	hero().spells={"72":5,"401":5}
	hero().offer=[];hero().pending=0
	clear_field()
	jump(320.2)
	var until: int=Time.get_ticks_msec()+30000
	while Time.get_ticks_msec()<until and role_actors("Boss").is_empty():await process_frame
	if not ck(role_actors("Boss").size()==1,"the last boss"):return
	w.equipment_collections.test_save_writer=func(_path: String,_data: Dictionary) -> Error:return ERR_CANT_CREATE
	role_actors("Boss")[0].take_hero_damage(9999999)
	ck(play.hero_run() and not play.pending.is_empty() and booked().size()==3 and on_disk().size()==3,"a refused save books nothing yet")
	w.equipment_collections.test_save_writer=Callable()
	while Time.get_ticks_msec()<until and play.hero_run():await process_frame
	var all: Array=["119272","119332","119342","119422","119432","119442","119532","119542"]
	ck(booked()==all and on_disk()==all,"the next save has the end and its goals together: "+str(on_disk()))
	await leave()

func reloads() -> void:
	var now: Array=booked()
	ck(w._save_game(true)==OK,"saved")
	var kept: Dictionary=JSON.parse_string(FileAccess.get_file_as_string(w.save_path()))
	play.state.erase(G.KEY)
	w._load_game(true)
	ck(booked()==now and not w.source_save_blocked,"a restart keeps the record: "+str(booked()))
	var old: Dictionary=kept.source_dungeon_play.duplicate(true)
	old.erase(G.KEY)
	ck(play.restore(old) and booked().is_empty(),"a save from before")
	w.dungeon_extras523.import_state({"schema":1,"orim_clears":{"3:hard":{"at":1,"seconds":9}},"orim_claimed":{"orim:3:hard":7}})
	ck(G.met(w,119352) and not G.met(w,119332) and not G.met(w,119462),"its hard clear counts, its boss stays open")
	ck(w._save_game(true)==OK and JSON.parse_string(FileAccess.get_file_as_string(w.save_path())).dungeon_extras523.orim_claimed=={"orim:3:hard":7.0},"the marks of the old stand-ins stay in the file")
	old[G.KEY]={"119332":true,"119342":"yes","nonsense":true}
	ck(play.restore(old) and booked()==["119332"] and not play.save_blocked,"a damaged entry goes alone")
	old[G.KEY]=[1,2]
	ck(play.restore(old) and booked().is_empty() and w._save_game(true)==OK,"a damaged record does not block the save")
	ck(play.restore(kept.source_dungeon_play) and booked()==now,"back")
	w.dungeon_extras523.import_state(kept.dungeon_extras523)

func quests() -> RefCounted:return controller._quest_window

func touch_area(control: Control, label: String) -> bool:
	if not ck(is_instance_valid(control) and control.is_visible_in_tree(),label+" can be touched"):return false
	await touch_at(control.get_global_transform_with_canvas()*(control.size*0.5))
	for i: int in 4:await process_frame
	return true

func row_area(index: int, part_name: String) -> Control:
	var scene: Node2D=quests()._row_scenes.get(index)
	if not is_instance_valid(scene):return null
	return area(scene.source_nodes.get(int(QUEST.ROWS[scene.source_member][part_name])))

func goal_text() -> String:
	var page: Node2D=quests()._page
	return str(page.source_nodes[int(quests()._layout.goal)].get_meta("source_text").original_options.text).replace("\n"," ")

func story_text() -> String:
	var page: Node2D=quests()._page
	return str(page.source_nodes[int(quests()._layout.story)].get_meta("source_text").original_options.text).replace("\n"," ")

## The withheld reward a text names, else "".
func unpaid_of(text: String) -> String:
	for line: String in [UNPAID_BOX,UNPAID_SCROLL]:
		if text.ends_with(line):return line
	return "" if not text.contains("획득할 수 없") else text

## The goal lines really drawn, top to bottom.
func goal_rows() -> Array:
	var first: Node2D=quests()._page.source_nodes[int(quests()._layout.goal)].get_meta("source_text")
	var rows: Array=[first.line_placements()[0].text]
	for row: Node2D in first.get_children():
		rows.append(row.line_placements()[0].text)
		ck(row.is_visible_in_tree() and row.line_placements().size()==1 and row.position.y==20.0*row.get_index()+20.0,"goal row %d under the one before" % rows.size())
	return rows

func shown_ids(count: int=6) -> Array:
	return quests()._quest_rows.slice(0,count).map(func(row: Dictionary) -> int:return int(row.get("source_id",0)))

func window_by_touch() -> void:
	w.level=79
	var page: RefCounted=await page_open()
	ck(seen(page_node(BUTTON)) and not seen(page_node(NEW)),"level 79: the button without its new mark")
	w.level=85
	page._toggle_hard()
	page.index=2
	page.hero=1
	page.refresh()
	ck(seen(page_node(NEW)),"level 85: the new mark")
	for i: int in 40:await process_frame
	await capture("page")
	if not await touch_area(area(page_node(BUTTON)),"업적"):return
	if not ck(controller.quest_window_is_open() and not controller.dungeon_window_is_open() and quests()._category=="achievement","the quest window on its 업적 tab"):return
	ck(shown_ids()==G.QUESTS,"the six first, in ID order: "+str(shown_ids()))
	ck(quests()._quest_rows.any(func(row: Dictionary) -> bool:return str(row.title).contains("오림") and int(row.get("source_id",0)) not in G.QUESTS),"the past seasons stay in the list")
	ck(range(6).all(func(i: int) -> bool:return quests()._row_scenes.has(i)),"all six are mounted")
	var texts: Array=[]
	var pictures: Array=[]
	var stories: Array=[]
	for i: int in 6:
		if i>0 and not await touch_area(row_area(i,"normal"),"row %d" % i):return
		texts.append(goal_text())
		ck(" ".join(goal_rows())==goal_text(),"every goal has its line: "+str(goal_rows()))
		stories.append(story_text())
		pictures.append(quests()._shown_rewards.map(func(reward: Dictionary) -> Array:return [int(reward.item),int(reward.amount)]))
		await capture("goals_%d" % G.QUESTS[i])
	evidence["goals"]=texts
	ck(texts[0]=="어둠의 제온으로 오림의 흔적 [하드 모드] 10장 클리어 (1/1) 빛의 메이브로 오림의 흔적 [하드 모드] 10장 클리어 (0/1)","빛과 어둠: "+texts[0])
	ck(texts[1].count("업적 달성 (0/1)")==4,"오림학 박사 waits for the four others: "+texts[1])
	ck(texts[2].count("(1/1)")==3 and texts[2].count("(0/1)")==7 and texts[2].contains("2장 클리어 (1/1)"),"오림 전문가: "+texts[2])
	ck(texts[3].contains("(1/1)") and texts[5].contains("(1/1)"),"폭탄광 and 마력의 달인")
	ck(texts[4].count("(1/1)")==2 and texts[4].contains("1장 대마법사 게렝 처치 (1/1)"),"보스 학살자: "+texts[4])
	ck(pictures==[[[TOKEN,800]],[[363662,1]],[[363652,1]],[],[],[]],"the slots show what is given: "+str(pictures))
	ck(stories.map(unpaid_of)==["","","",UNPAID_BOX,UNPAID_SCROLL,UNPAID_BOX],"the empty slots are explained before the claim: "+str(stories))
	await goals_scroll()
	# The X leads back to the same page.
	await touch_area(area(quests()._scene.source_nodes[QUEST.CLOSE]),"X")
	for i: int in 10:await process_frame
	page=controller.dungeon_window()
	ck(controller.dungeon_window_is_open() and not controller.quest_window_is_open() and page.tab=="orim" and page.hard and page.index==2 and page.hero==1,"back on the same page: "+str(page.place()))
	await touch_area(area(page_node(BUTTON)),"업적 again")
	quests()._select_category("main")
	quests()._select_category("achievement")
	ck(shown_ids()==G.QUESTS and quests().returns(),"another tab and back: still the six first")
	BACK.press_escape(root)
	for i: int in 10:await process_frame
	ck(controller.dungeon_window_is_open() and not controller.quest_window_is_open(),"so does the back key")
	h._close_workspace()
	h.open_quests()
	await frames()
	for i: int in 60:await process_frame
	await capture("ordinary")
	quests()._select_category("achievement")
	ck(shown_ids()!=G.QUESTS and not quests().returns(),"the ordinary quest window keeps its own order: "+str(shown_ids()))
	await touch_area(area(quests()._scene.source_nodes[QUEST.CLOSE]),"X of the ordinary window")
	ck(not controller.dungeon_window_is_open() and not controller.quest_window_is_open(),"and its X closes it")

## Ten goals are higher than their list: they are drawn by a drag.
func goals_scroll() -> void:
	await touch_area(row_area(2,"normal"),"오림 전문가")
	var list: Node2D=quests()._page.source_nodes[int(quests()._layout.goals)]
	var content: Node2D=list.get_meta("source_list_content")
	var hit: Control=null
	for child: Node in list.find_children("*","Control",true,false):
		if (child as Control).is_visible_in_tree() and (child as Control).size.y>50.0:hit=child
	if not ck(hit!=null,"the goals take touches"):return
	var from: float=content.position.y
	var at: Vector2=hit.get_global_transform_with_canvas()*(hit.size*0.5)
	press_screen(at,true)
	for i: int in 8:
		var drag:=InputEventScreenDrag.new()
		drag.index=7;drag.position=at-Vector2(0,30.0*(i+1));drag.relative=Vector2(0,-30)
		root.push_input(drag,true)
		await process_frame
	press_screen(at-Vector2(0,240),false)
	await frames()
	evidence["scroll"]=[from,content.position.y]
	ck(content.position.y<from-20.0,"a drag shows the last goals: %.0f" % (content.position.y-from))
	await capture("goals_scrolled")
	await touch_area(row_area(3,"normal"),"폭탄광")
	ck(is_equal_approx(content.position.y,from),"the next one starts at its first line")

## --- Rewards ----------------------------------------------------------------------

func owned(item: int, bless: int=0) -> Array:
	var found: Array=[]
	for uid: String in w.item_instances:
		var record: Dictionary=w.item_instances[uid].get("record",{})
		if int(record.get("source_item_class_id",0))==item and (bless==0 or int(record.get("source_bless_raw",1))==bless):found.append(uid)
	return found

func amount(item: int, bless: int=0) -> int:
	var names: Dictionary={}
	for uid: String in owned(item,bless):names[str(w.item_instances[uid].name)]=true
	var sum: int=0
	for name: String in names:sum+=int(w.inventory.get(name,0))
	return sum

## The red dot of the 업적 tab if the six were all there is.
func tab_mark() -> bool:
	var service: RefCounted=w.quest_service
	var all: Array=service.quests.duplicate()
	var growth: Variant=w.growth96
	w.growth96=null
	service.quests.assign(all.filter(func(row: Dictionary) -> bool:return int(row.get("source_id",0)) in G.QUESTS))
	ck(service.quests.size()==6,"the six quests")
	var marked: bool=quests()._first_receivable(w,service,"achievement")
	service.quests.assign(all)
	w.growth96=growth
	return marked

func rewards() -> void:
	w._clear_monsters()
	w.field_population.set_process(false)
	var page: RefCounted=await page_open()
	await touch_area(area(page_node(BUTTON)),"업적")
	var before: Dictionary={}
	for item: int in [TOKEN,363662,363652,BOX,SCROLL]:before[item]=amount(item)
	# A refused save pays nothing.
	w.equipment_collections.test_save_writer=func(_path: String,_data: Dictionary) -> Error:return ERR_CANT_CREATE
	await touch_area(row_area(0,"receive"),"수락 of 빛과 어둠")
	w.equipment_collections.test_save_writer=Callable()
	w.quest_auto.retry_at=0.0
	ck(unpaid_of(str(h.message_label.text))=="","a refused claim speaks of the save only: "+str(h.message_label.text))
	ck(amount(TOKEN)==before[TOKEN] and not w.quest_service.claimed.has(G.quest_key(99912)),"a refused save pays nothing and leaves it open")
	ck(controller.orim_achievements(w)=={"offered":true,"claimable":true} and tab_mark(),"something to receive: both marks")
	for i: int in 6:
		if i==3:ck(controller.orim_achievements(w)=={"offered":true,"claimable":false} and not tab_mark(),"only the three that give nothing are left: neither mark calls")
		h.show_message("")
		if not await touch_area(row_area(i,"receive"),"수락 of %d" % G.QUESTS[i]):return
		var said: String=str(h.message_label.text).replace(" · "," ")
		ck(said==["","","",UNPAID_BOX,UNPAID_SCROLL,UNPAID_BOX][i],"%d: a claim that pays nothing says so: %s" % [G.QUESTS[i],said])
		ck(unpaid_of(story_text())==["","","",UNPAID_BOX,UNPAID_SCROLL,UNPAID_BOX][i],"%d: and its detail keeps saying it: %s" % [G.QUESTS[i],story_text()])
		if i==3:await capture("claimed_unpaid")
		for frame: int in 4:await process_frame
		ck(w.quest_service.claimed.has(G.quest_key(G.QUESTS[i])),"%d is received: %s" % [G.QUESTS[i],str(w.quest_auto.failures.get(G.quest_key(G.QUESTS[i]),""))])
	ck(shown_ids()==G.QUESTS and quests()._quest_rows.slice(0,6).all(func(row: Dictionary) -> bool:return row.completed),"they stay in their places when done")
	await capture("done")
	await touch_area(row_area(1,"normal"),"오림학 박사")
	ck(goal_text().count("(1/1)")==4,"오림학 박사: the four others are done: "+goal_text())
	await touch_area(area(quests()._scene.source_nodes[QUEST.CLOSE]),"X")
	for i: int in 10:await process_frame
	ck(controller.dungeon_window_is_open() and seen(page_node(BUTTON)) and not seen(page_node(NEW)),"nothing left: no new mark")
	h._close_workspace()
	var got: Dictionary={}
	for item: int in before:got[item]=amount(item)-int(before[item])
	evidence["got"]=got
	ck(got=={TOKEN:800,363662:1,363652:1,BOX:0,SCROLL:0},"each reward once: "+str(got))
	ck(not w.inventory.keys().any(func(name: String) -> bool:return name.contains("장신구 마법 주문서") and name.contains("(이벤트)")),"no held stand-in for the retired ones")
	for id: int in [99942,99952,99962]:
		var plan: Dictionary=w.quest_service.source.reward_plan(w.quest_service.index[G.quest_key(id)],w.quest_auto.context)
		ck(plan.ok and plan.items.is_empty() and plan.source_retired_rewards.size()==1 and plan.source_retired_rewards[0].reason=="user_display_label_item_retirement","%d: its reward is a retired event item: %s" % [id,str(plan.source_retired_rewards)])
	for item: int in before:
		for uid: String in owned(item):
			var entry: Dictionary=w.item_instances[uid]
			ck(entry.record.get("source_m_native_item")==true and not str(entry.name).begins_with("[원본 보상]") and not entry.record.get("source_pending_use",false),"%d is the original usable item: %s" % [item,entry.name])
	for id: int in G.QUESTS:ck(not w.quest_auto.complete(w,[G.quest_key(id)] as Array[String]),"%d is not paid twice" % id)
	w._load_game(true)
	ck(amount(TOKEN)-int(before[TOKEN])==800 and w.quest_service.claimed.has(G.quest_key(99922)),"a restart keeps them")
	titles()

func titles() -> void:
	var held=w.item_appellation523
	held._checked_ms=-100000
	var title: Dictionary=held.active()
	evidence["title"]=title
	ck(int(title.get("id",0))==2632 and int(title.values.get("xp",0))==5 and int(title.values.get("ranged_evasion",0))==2 and title.unmapped==["MeleeEvasion"],"오림학 박사 is the active title: "+str(title))
	ck(w._active_item_buff_total("ranged_evasion")>=2,"its evasion reaches the hero")
	var name: String=str(w.item_instances[owned(363662)[0]].name)
	var count: int=w.inventory[name]
	w.inventory.erase(name)
	held._checked_ms=-100000
	title=held.active()
	ck(int(title.get("id",0))==2622 and int(title.values.get("xp",0))==2 and int(title.values.get("ranged_evasion",0))==1,"without its emblem 오림 전문가: "+str(title))
	w.inventory[name]=count
	held._checked_ms=-100000

## --- Missing parts ----------------------------------------------------------------

func not_offered() -> void:
	var index: Dictionary=w.quest_service.index
	w.quest_service.index={}
	var page: RefCounted=await page_open()
	ck(page.is_open() and page_node(BUTTON)==null and seen(page_node(CHALLENGE)),"no quests: the page without the button")
	w.quest_service.index=index
	var window: RefCounted=controller._quest_window
	controller._quest_window=null
	controller._unavailable_workspace_windows[controller.QUEST_WINDOW_SCRIPT]=true
	page.refresh()
	ck(page.is_open() and page_node(BUTTON)==null and not controller.open_orim_achievements().ok and page.is_open(),"no quest window: the same")
	controller._unavailable_workspace_windows.erase(controller.QUEST_WINDOW_SCRIPT)
	controller._quest_window=window
	page.refresh()
	ck(seen(page_node(BUTTON)),"and back")
	h._close_workspace()
	await frames()
