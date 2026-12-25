extends SceneTree
## The ten 보스 소환석 of 지배의 탑 정상 on actual Main (user decision
## 2026-12-24): there in their original hours only, one each; a broken stone
## stands up as the boss of the same name, with its original body, level 95,
## boss mark and drops; the stone returns after the boss timer.
const QA=preload("res://tests/qa_class_selection.gd")
const PRESENCE=preload("res://tests/pack_presence.gd")
const PROFILE=preload("res://tests/pack_profile.gd")
const DEF=preload("res://scripts/resources/current523_definition_rows.gd")
const SPAWNS=preload("res://scripts/maps/current523_source_spawns.gd")
const FORMS=preload("res://scripts/monsters/npc_second_form523.gd")
const QUEST=preload("res://scripts/domination/domination_stone_quest.gd")
const SUMMIT: int=47223
## Monday 2026-12-28 13:00 and 11:00 KST.
const OPEN: int=1798430400
var world: Node
var checks: int=0
var failures: Array[String]=[]
var evidence: Dictionary={}

func check(ok: bool,label: String) -> bool:
	checks+=1
	if not ok:
		failures.append(label)
		printerr("DOMINATION_STONES_FAIL: ",label)
	return ok

func _initialize() -> void: run.call_deferred()

func run() -> void:
	check(FORMS.STONE_FORMS.size()==10 and Time.get_datetime_dict_from_unix_time(OPEN+9*3600).weekday==1 and Time.get_datetime_dict_from_unix_time(OPEN+9*3600).hour==13,"ten stones; the fixture is a Monday 13:00 KST")
	var installed: bool=PROFILE.pack_configured()
	if installed:await play()
	else: check(not "--domination-stones" in OS.get_cmdline_user_args(),"the original pack is required")
	print("DOMINATION_STONES_RESULT ",JSON.stringify(PRESENCE.partial({"checks":checks,"failures":failures,"evidence":evidence},installed,"지배의 보스 소환석 on actual Main")))
	quit(0 if failures.is_empty() else 1)

func frames(count: int) -> void:
	for _i: int in count:await process_frame

func appears(slot: Dictionary) -> TwilightMonster:
	var until: int=Time.get_ticks_msec()+120000
	while not is_instance_valid(slot.monster) and Time.get_ticks_msec()<until:
		slot.remaining=0.0
		world.field_population._spawn_slot(slot)
		await process_frame
	return slot.monster if is_instance_valid(slot.monster) else null

func beat(slot: Dictionary) -> void:
	var monster: TwilightMonster=slot.monster
	monster.take_damage(monster.max_hp*4,false,"melee")
	for _i: int in 1200:
		if slot.monster!=monster:break
		await process_frame

func words(name: String) -> String: return name.get_slice("] ",name.get_slice_count("] ")-1).replace("보스 소환석","").replace(" ","")

func play() -> void:
	for stone: int in FORMS.STONE_FORMS:
		var from: Dictionary=DEF.row("NpcClass",stone)
		var to: Dictionary=DEF.row("NpcClass",int(FORMS.STONE_FORMS[stone]))
		check(words(str(from.Name))==words(str(to.Name)) and SPAWNS.ui_boss(int(to.ID)),"%s -> %s"%[from.Name,to.Name])
	root.size=Vector2i(1280,720)
	world=load("res://Main.tscn").instantiate()
	root.add_child(world);current_scene=world
	world.save_timer=-1000000.0
	if not check(QA.enter_game(world,"기사"),"actual Main starts"):return
	await QA.wait_for_aden_source(self,world)
	world.set_process(false)
	world.player.set_physics_process(false)
	world.level=99
	var box: Dictionary=DEF.row("Territories",169583)
	var entered: Dictionary=await world.content523_enter_land_loading(SUMMIT,[int(box.StartX),int(box.StartY),int(box.EndX),int(box.EndY)],world.MAP523_ARRIVAL_WAIVE+world.DUNGEON523_ENTRY_WAIVE+["PccheckLog"],{"gold":world.gold})
	if not check(entered.get("ok",false),"지배의 탑 정상: %s"%entered.get("reason","")):return
	await frames(20)
	world.field_population.set_process(false)
	var stones: Dictionary={}
	for slot: Dictionary in world.field_population.slots:
		var npc: int=FORMS.npc_of(str(slot.region.get("source_m_key","")))
		if FORMS.STONE_FORMS.has(npc):
			check(not stones.has(npc),"one of %d"%npc)
			stones[npc]=slot
	if not check(stones.size()==10,"ten stones stand at the summit: %s"%[stones.keys()]):return
	for npc: int in stones:
		var slot: Dictionary=stones[npc]
		var region: Dictionary=slot.region
		check(SPAWNS.seconds_until_open(region.source_open_windows,OPEN)==0 and SPAWNS.seconds_until_open(region.source_open_windows,OPEN-7200)==3600 and region.respawn_time>=86400.0,"%d: weekdays from 12:00, back in a day: %s %s"%[npc,region.source_open_windows,region.respawn_time])
		# The hours are the table's; the fight is tried at any hour.
		region.erase("source_open_windows")
		var at: Vector2=world.field_map.coordinates.to_world(Vector2((region.source_rect as Rect2i).position))
		var near: Dictionary=world.field_map.nearest_clear_point(at,12)
		if not check(near.get("ok",false) and await world.prepare_map_point(near.position),"%d: ground by the stone"%npc):continue
		world.player.global_position=near.position
		world.refresh_map_after_jump()
		await frames(2)
		var stone: TwilightMonster=await appears(slot)
		if not check(stone!=null and stone.source_m_npc_id==npc and is_instance_valid(stone.source_m_view) and not stone.shows_boss_marker(),"%d: the stone: %s"%[npc,slot.get("patch523_spawn_hold","")]):continue
		await beat(slot)
		var boss: TwilightMonster=await appears(slot)
		if not check(boss!=null and boss.source_m_npc_id==int(FORMS.STONE_FORMS[npc]),"%d: its boss: %s"%[npc,slot.get("patch523_spawn_hold","")]):continue
		evidence[str(boss.source_m_npc_id)]=[boss.monster_name,boss.monster_level,boss.max_hp]
		check(boss.monster_level==95 and boss.shows_boss_marker() and is_instance_valid(boss.source_m_view) and boss.loot_source_identity.get("current_source_admitted")==true,"%s: level %d, mark, body and drops"%[boss.monster_name,boss.monster_level])
		await beat(slot)
		var state: Dictionary=world.field_population.boss_director.state_for(str(world.field_map.data.map_id),region)
		check(str(state.phase)=="cooldown" and float(state.ready_at)-Time.get_unix_time_from_system()>86000.0,"%s: a day until the next stone"%boss_name(npc))
	await weekly_quest()
	world.queue_free()
	await frames(2)

## The weekly 지배석 퀘스트 of this floor: minutes alive on its Land, last hits
## on its monsters, the original reward once, and a save from before it counted.
func weekly_quest() -> void:
	var stones: RefCounted=world.domination_stones
	var by_type: Dictionary={}
	var floor_id: int=0
	for floor: Dictionary in stones.board():
		if str(stones.contract().towers[int(floor.tower)].name)!="지배의 탑":continue
		floor_id=int(floor.floor_id)
		for slot: Dictionary in floor.slots:by_type[int(slot.quest.goals[0].goal_type_id)]=slot
	if not check(by_type.size()==3,"three quests of three goal types: %s"%[by_type.keys()]):return
	check(not QUEST.claim(stones).get("ok",true),"nothing to claim before a quest is taken")
	check(stones.accept(floor_id,int(by_type[863].slot)).get("ok",false),"the stay quest is taken")
	check(int(QUEST.goal(stones).class_id)==SUMMIT and QUEST.land(world)==SUMMIT,"its Land is this map")
	for _second: int in 61:QUEST.tick(stones,1.0)
	check(QUEST.progress(stones)==1 and int(stones.state.accepted.seconds)==1,"a minute here counts once: %s"%stones.state)
	var hp: int=world.hp
	world.hp=0
	for _second: int in 61:QUEST.tick(stones,1.0)
	world.hp=hp
	check(QUEST.progress(stones)==1,"not while dead")
	var old: Dictionary=stones.export_state()
	for key: String in ["progress","seconds"]:old.accepted.erase(key)
	var taken: Dictionary=old.accepted.duplicate()
	stones.import_state(JSON.parse_string(JSON.stringify(old)))
	check(stones.state.accepted==taken and QUEST.progress(stones)==0 and not QUEST.claimed(stones) and not stones.save_blocked,"an older save keeps its quest and starts at 0")
	stones.state.accepted={}
	stones.accept(floor_id,int(by_type[574].slot))
	var member: int=QUEST.members(int(QUEST.goal(stones).class_id)).keys()[0]
	QUEST.record_kill(stones,member,false)
	QUEST.record_kill(stones,1,true)
	check(QUEST.progress(stones)==0,"another's last hit and another monster do not count")
	QUEST.record_kill(stones,member,true)
	check(QUEST.progress(stones)==1 and not QUEST.claim(stones).get("ok",true),"an own last hit counts; no reward yet")
	stones.state.accepted["progress"]=int(QUEST.goal(stones).amount)-1
	# The last kill reads no stone table (a freeze in the hunt) and names the quest.
	var held_contract: Dictionary=stones._contract
	stones._contract={}
	QUEST.record_kill(stones,member,true)
	check(stones._contract.is_empty() and not QUEST.title(stones).is_empty(),"the finishing kill loads no stone table")
	stones._contract=held_contract
	check(QUEST.title(stones)==str(QUEST.accepted(stones).title),"the quest's own name")
	QUEST.record_kill(stones,member,true)
	check(QUEST.done(stones) and QUEST.progress(stones)==int(QUEST.goal(stones).amount),"the goal is met and stops there")
	quest_tab_follows(stones,member)
	var reward: Dictionary=QUEST.accepted(stones).rewards[0]
	var item: String=str(world.source_item_record(int(reward.item_class_id)).name)
	var held: int=int(world.inventory.get(item,0))
	var claimed: Dictionary=QUEST.claim(stones)
	check(claimed.get("ok",false) and int(world.inventory.get(item,0))==held+int(reward.amount),"the original reward: %s"%claimed)
	check(not QUEST.claim(stones).get("ok",true) and int(world.inventory.get(item,0))==held+int(reward.amount),"only once")
	# A clock set back keeps the week: its quest, count and taken reward.
	var kept: String=JSON.stringify(stones.state)
	stones.now_override=stones._now()-7*86400
	stones.board()
	check(JSON.stringify(stones.state)==kept and not QUEST.claim(stones).get("ok",true),"a clock set back gives no second reward")
	stones.now_override=stones._now()+14*86400
	stones.board()
	check(stones.state.accepted.is_empty() and QUEST.progress(stones)==0 and QUEST.carried(stones).is_empty(),"the next week starts anew")
	await late_reward(stones,floor_id,int(by_type[574].slot))
	stones.now_override=-1

## A reward not taken in its week waits through the next one (user decision
## 2026-12-25): the window's own button gives it once, then this week's quest.
func late_reward(stones: RefCounted, floor_id: int, slot: int) -> void:
	stones.accept(floor_id,slot)
	# As a save from before the met goal was marked.
	stones.state.accepted["progress"]=int(QUEST.goal(stones).amount)
	var quest: Dictionary=QUEST.accepted(stones)
	var amount: int=int(quest.rewards[0].amount)
	var item: String=str(world.source_item_record(int(quest.rewards[0].item_class_id)).name)
	var held: int=int(world.inventory.get(item,0))
	stones.now_override=stones._now()+7*86400
	var ui: Variant=world.hud.original_main_ui_controller
	if not check(ui.try_open_domination_window(world).get("ok",false),"the window opens in the next week"):return
	var view: RefCounted=ui._domination_window
	view._tab="quest"
	view._floor=floor_id
	view._tower=int(stones.contract().floors[floor_id].tower)
	view._stage()
	await process_frame
	check(shown(view,"Btn_Reward") and not shown(view,"Btn_Quest") and stones.state.accepted.is_empty(),"last week's reward waits, its quest is over")
	world.source_save_blocked=true
	await press(view,"Btn_Reward")
	check(int(world.inventory.get(item,0))==held and not QUEST.carried(stones).is_empty(),"a refused save keeps the reward")
	world.source_save_blocked=false
	check(world._save_game(true)==OK,"the waiting reward is saved")
	world._load_game(true)
	check(not QUEST.carried(stones).is_empty(),"and read back")
	view._stage()
	await process_frame
	await press(view,"Btn_Reward")
	check(int(world.inventory.get(item,0))==held+amount and QUEST.carried(stones).is_empty(),"one touch gives it: %d -> %d"%[held,int(world.inventory.get(item,0))])
	check(shown(view,"Btn_Quest") and not shown(view,"Btn_Reward"),"then this week's quest can be taken")
	world._load_game(true)
	check(int(world.inventory.get(item,0))==held+amount and not QUEST.claim(stones).get("ok",true),"only once, also after a reload")
	ui.close_domination_window()

func quest_button(view: RefCounted, part: String) -> Node2D:
	var at: Dictionary=view._locate(view._scene,view._last_out,view.P_QUEST+"Nd_List_Quest/"+part)
	return at.player.source_nodes[at.offset] if at.get("ok",false) else null

func shown(view: RefCounted, part: String) -> bool:
	var node:=quest_button(view,part)
	return node!=null and node.is_visible_in_tree()

func press(view: RefCounted, part: String) -> void:
	var node:=quest_button(view,part)
	if not check(node!=null and node.has_meta("source_button"),part+" is a button"):return
	var area: Control=node.get_meta("source_button")._input_area
	var at: Vector2=area.get_global_transform_with_canvas()*(area.size*0.5)
	for down: bool in [true,false]:
		var event:=InputEventScreenTouch.new()
		event.position=at
		event.pressed=down
		root.push_input(event,true)
		await process_frame
	for _i: int in 3:await process_frame

## The open 퀘스트 tab shows the count and 보상 받기 of a goal met meanwhile.
func quest_tab_follows(stones: RefCounted, member: int) -> void:
	var ui: Variant=world.hud.original_main_ui_controller
	if not check(is_instance_valid(ui) and ui.try_open_domination_window(world).get("ok",false),"the stone window opens"):return
	var view: RefCounted=ui._domination_window
	var goal: int=int(QUEST.goal(stones).amount)
	stones.state.accepted["progress"]=goal-1
	view._tab="quest"
	view._floor=int(stones.state.accepted.floor_id)
	view._tower=int(stones.contract().floors[view._floor].tower)
	view._stage()
	var button: Dictionary=view._locate(view._scene,view._last_out,"Btn_Reward/Normal")
	check(button.get("ok",false) and not button.player.source_nodes[button.offset].visible,"보상 받기 is still off")
	QUEST.record_kill(stones,member,true)
	button=view._locate(view._scene,view._last_out,"Btn_Reward/Normal")
	var shown: Array=view._quest_rows.map(func(row: Dictionary) -> String:
		var label: Dictionary=view._locate(row.scene,row.out,"Panel/Nd_Normal/Label_Amount")
		return "\n".join(label.player.source_nodes[label.offset].get_meta("source_text").source_lines))
	check(button.player.source_nodes[button.offset].visible and shown.any(func(text: String) -> bool:return text.contains("%d/%d"%[goal,goal])),"it lights up with the last count: %s"%[shown])
	ui.close_domination_window()

func boss_name(npc: int) -> String: return str(DEF.row("NpcClass",int(FORMS.STONE_FORMS[npc])).Name)
