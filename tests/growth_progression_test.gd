extends SceneTree
## Numeric fixture costs/node topology are TEST ONLY; not a claim about Lineage M.
var failures: Array[String] = []
var checks: int = 0
var world
const Growth = preload("res://scripts/growth/growth_runtime.gd")
func _initialize() -> void: call_deferred("_run")
func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok: failures.append(message); print("GROWTH_FAIL: "+message)
func act(action: String, id: String = "", count: int = 1) -> Dictionary:
	return world.growth.execute(action,id,count,int(world.growth.state.revision))
func recharge_instance() -> String:
	for id: String in world.item_instances:
		if not world.growth.source523.recharge(world.item_instances[id]).is_empty(): return id
	return ""
func tap(button: Control) -> void:
	var position: Vector2 = button.get_global_transform_with_canvas()*(button.size/2)
	for pressed: bool in [true,false]:
		var event := InputEventScreenTouch.new()
		event.index=93
		event.position=position
		event.pressed=pressed
		root.push_input(event,true)

func _run() -> void:
	root.size=Vector2i(1280,720)
	world = load("res://Main.tscn").instantiate()
	root.add_child(world)
	await process_frame
	await process_frame
	world.set_process(false)
	world.hud.complete_class_selection()
	world.player.set_physics_process(false)
	var rt = world.growth
	check(rt.config.emblems.size()==7 and rt.config.guardians.size()==6,"official catalogue scope")
	check(rt.config.probabilities_by_target_stage.size()==30,"30 official probability rows")
	for row: Array in rt.config.probabilities_by_target_stage:
		check(absf(float(row[0])+float(row[1])+float(row[2])-100.0)<0.00001,"probability sum")
	check(rt.cost_for("eva",0)==20 and not rt.quote("enhance","eva").ok,"verified first cost still requires actual points")
	check(not rt.quote("activate","joe_0").ok,"unknown official node blocks")
	check(not act("recharge","missing").ok,"insufficient inventory rejects")
	world._grant_playtest_catalog_variant("m523:item:117294",3)
	check(world._save_game(true)==OK,"baseline durable save")
	var revision: int = int(rt.state.revision)
	var first_material: String = recharge_instance()
	check(act("recharge",first_material).ok and rt.state.points==100,"real source inventory conversion")
	check(not rt.execute("recharge",first_material,1,revision).ok,"duplicate stale request rejects")
	check(world.inventory["축복의 성수(중)"]==2,"duplicate does not consume")
	var before: Dictionary = rt.state.duplicate(true)
	world.equipment_collections.test_save_writer = func(_p: String,_d: Dictionary) -> Error: return ERR_CANT_CREATE
	check(not act("recharge",recharge_instance()).ok,"save failure rejects")
	check(rt.state==before and world.inventory["축복의 성수(중)"]==2,"save failure rolls back state/material")
	world.equipment_collections.test_save_writer = Callable()
	world._load_game(true)
	check(rt.state.points==100 and world.inventory["축복의 성수(중)"]==2,"whole game reload")
	# Synthetic deterministic economy for behavioral coverage. Never shipped in config.
	rt.config.enhancement_costs.fill(1)
	rt.config.reset_cost = 1
	var hp_before: int = world._effective_max_hp()
	check(act("enhance","eva").ok,"single enhance")
	check(world._effective_max_hp()==hp_before+10*int(rt.progress("eva").stage),"HP effect reaches actual world")
	check(act("enhance","eva",5).ok and rt.progress("eva").attempts==6,"five enhance transaction")
	var spent: int = int(rt.progress("eva").spent)
	var points: int = int(rt.state.points)
	check(act("reroll","eva").ok,"reroll costs independently")
	check(rt.state.points==points-1 and rt.progress("eva").spent==spent,"reroll excluded from refund ledger")
	world._grant_playtest_catalog_variant("m523:item:231772",1)
	check(act("reset","eva").ok,"reset consumes scroll")
	check(rt.state.points==points-1+spent and world._effective_max_hp()==hp_before,"reset refund/stat removal")
	check(rt.progress("eva").stage==0 and rt.progress("eva").attempts==0,"reset stage/count")
	# 2026-12-10: 수호석 제작 pays the original 65291 stack (receipted), never a
	# name balance; a bare name count cannot pay it.
	world.inventory["축복 부여 주문서(각인)"] = 2
	world.inventory["마력의 돌"] = 100
	check(not act("craft_stone_engraved").ok and int(world.inventory.get("수호석",0))==0 and world.inventory["축복 부여 주문서(각인)"]==2,"a bare name count cannot pay the stone recipe")
	world.inventory.erase("축복 부여 주문서(각인)")
	world.inventory["수호석"] = 1
	world.inventory["마력의 돌"] = 0
	# Exercise the real source root and child, without replacing the shipped rules.
	world.inventory["수호석"] = 200
	var n: Dictionary = rt.node("source523_2022")
	check(act("activate",n.id).ok,"source activation prepares selection")
	check(world.inventory["수호석"]==200 and not rt.state.pending.is_empty(),"source payment waits for selection")
	check(not act("activate",n.id).ok,"second pending activation blocked")
	world._load_game(true)
	check(not rt.state.pending.is_empty(),"pending survives close/load")
	var loser: int = (int(rt.state.searches[n.id].winner)+1)%int(n.cards)
	check(act("choose","",loser).ok and not rt.state.nodes.has(n.id),"failed card removed without unlocking")
	check(world.inventory["수호석"]==199,"failed source attempt paid once")
	world._load_game(true)
	check(rt.state.searches[n.id].failed.has(loser),"failed card persists across reload")
	check(act("activate",n.id).ok and world.inventory["수호석"]==199,"retry prepares without prepaying")
	check(not act("choose","",loser).ok,"failed card cannot be selected twice")
	check(act("choose","",int(rt.state.searches[n.id].winner)).ok and rt.state.nodes.has(n.id),"correct card unlocks")
	check(not act("choose","",2).ok,"duplicate reveal blocked")
	check(act("representative",n.id).ok,"source invocation selection")
	var hit_before: int=world._equipment_accuracy_bonus("melee")
	check(act("activate","source523_2032").ok,"source prerequisite unlocks stat slot")
	check(act("choose","",int(rt.state.searches.source523_2032.winner)).ok,"source stat card selected")
	check(world._equipment_accuracy_bonus("melee")==hit_before+1,"source stats apply independently of representative")
	world._load_game(true)
	check(world._equipment_accuracy_bonus("melee")==hit_before+1,"reload does not double effects")
	var saved_state: Dictionary = rt.state.duplicate(true)
	var source_stats: Dictionary = saved_state.duplicate(true)
	source_stats.nodes=[];source_stats.searches={};source_stats.guardian_representatives={}
	for group: Dictionary in rt.config.guardians:
		if int(group.server_limit_set_id)!=0: continue
		for source_node: Dictionary in group.nodes: source_stats.nodes.append(source_node.id)
	var source_hp: int=world._effective_max_hp()
	var source_str: int=world._effective_attribute("STR")
	var source_crit: int=world._player_critical_damage(100,"melee")
	check(rt.validate(source_stats).is_empty(),"complete available source topology validates")
	rt.restore(source_stats); world._invalidate_equipment_static()
	check(rt.bonus("max_hp:flat")==750 and world._effective_max_hp()>=source_hp+750,"original HP rewards plus existing CON scaling reach Main")
	check(world._effective_attribute("STR")==source_str+2,"original attribute rewards reach Main")
	check(world._player_critical_damage(100,"melee")==source_crit+9,"original flat critical damage reaches Main")
	rt.restore(saved_state); world._invalidate_equipment_static()
	var mp_before: int = world._effective_max_mp()
	var damage_before: int = world._equipment_additional_damage("melee")
	var ac_before: int = world._effective_ac()
	var stat_fixture: Dictionary = saved_state.duplicate(true)
	for eid: String in ["sayha","paagrio","maphr"]:
		stat_fixture.emblems[eid] = {"stage":3,"attempts":1,"spent":1,"guaranteed":false}
	rt.restore(stat_fixture)
	check(world._effective_max_mp()==mp_before+6,"Sayha MP reaches world")
	check(world._equipment_additional_damage("melee")==damage_before+1,"Paagrio damage reaches world")
	check(world._effective_ac()==ac_before-1,"Maphr signed AC reaches world")
	var effect_fixture: Dictionary = saved_state.duplicate(true)
	for eid: String in ["eva","sayha","grankain","einhasad"]:
		effect_fixture.emblems[eid] = {"stage":30,"attempts":20,"spent":20,"guaranteed":false}
	rt.restore(effect_fixture)
	world.mp=0
	world.mp_recovery_elapsed=0
	# The natural recovery (WIS, level) has its own 15 s clock: held here.
	world.natural_mp_elapsed=-1.0e9
	world._tick_catalog_recovery(world.UNIQUE_RECOVERY_INTERVAL)
	check(world.mp>=5,"Sayha regeneration reaches actual world tick")
	world.inventory["체력 회복제"]=1
	world.item_use_cooldowns.clear()
	world.hp=1
	world._use_healing_item("체력 회복제",10)
	check(is_equal_approx(float(world.item_use_cooldowns[world.HP_POTION_COOLDOWN_KEY]),world.HP_POTION_COOLDOWN_SECONDS*.9),"Eva reduces actual potion cooldown")
	check(rt.incoming_damage(100)==87,"source Grankain10 plus sourceEinhasad3 follow the existing local percentage adapter")
	var dev_save: Dictionary=rt.state.duplicate(true)
	dev_save.profile="development"
	check(not rt.validate(dev_save).is_empty(),"normal mode rejects development save")
	rt.restore(saved_state)
	var limit_fixture: Dictionary = saved_state.duplicate(true)
	limit_fixture.emblems["eva"] = {"stage":30,"attempts":20,"spent":20,"guaranteed":false}
	rt.restore(limit_fixture)
	check(not rt.quote("enhance","eva").ok,"max stage/attempt cap enforced")
	rt.restore(saved_state)
	var invalid: Dictionary = Growth.fresh()
	invalid.points = -1
	check(not rt.validate(invalid).is_empty(),"negative points rejected")
	invalid = Growth.fresh(); invalid.schema=9
	check(not rt.validate(invalid).is_empty(),"future schema rejected")
	world.hud.toggle_menu()
	for i: int in range(3): await process_frame
	var menu_tile: Button = world.hud.workspace.find_child("MenuTile_emblems",true,false)
	tap(menu_tile)
	for i: int in range(3): await process_frame
	check(world.hud.workspace.visible and world.hud.active_section=="emblems","real menu workspace route")
	check(world.hud.workspace.find_child("GrowthAction_enhance1",true,false)!=null,"enhance action reachable")
	var view: Control = world.hud.workspace.find_child("GrowthView",true,false)
	var first_tab: Button = view.find_child("GrowthTab_eva",true,false)
	var origin: Vector2 = first_tab.get_global_transform_with_canvas()*(first_tab.size/2)
	var press := InputEventScreenTouch.new()
	press.index=94; press.position=origin; press.pressed=true
	root.push_input(press,true)
	var drag := InputEventScreenDrag.new()
	drag.index=94; drag.position=origin+Vector2(0,-55); drag.relative=Vector2(0,-55)
	root.push_input(drag,true)
	press=InputEventScreenTouch.new()
	press.index=94; press.position=origin+Vector2(0,-55); press.pressed=false
	root.push_input(press,true)
	await process_frame
	check(view.scroll.scroll_vertical>0 and view.selected=="eva" and view.request.is_empty(),"native swipe scrolls without activating button")
	var action_button: Button = view.find_child("GrowthAction_enhance1",true,false)
	if view.scroll.is_ancestor_of(action_button): view.scroll.ensure_control_visible(action_button)
	for i: int in range(3): await process_frame
	tap(action_button)
	for i: int in range(3): await process_frame
	check(not view.request.is_empty(),"native Android-style tap opens confirmation")
	var cancel_button: Button = view.find_child("GrowthCancel",true,false)
	if cancel_button != null:
		view.scroll.ensure_control_visible(cancel_button)
		for i: int in range(3): await process_frame
		var unchanged: Dictionary = rt.state.duplicate(true)
		tap(cancel_button)
		await process_frame
		check(rt.state==unchanged and view.request.is_empty(),"native cancel leaves state and cost intact")
	var previous_revision: int=int(rt.state.revision)
	view._prepare("enhance","eva",1)
	view._confirm()
	check(view.submitting,"enhancement blocks actions during presentation")
	check(view.card_faces.is_empty() and view.find_child("GuardianCards",true,false)==null,"emblem enhancement never mounts guardian cards")
	view._confirm()
	check(int(rt.state.revision)==previous_revision+1,"duplicate during animation cannot spend twice")
	world.hud._close_workspace()
	check(not world.hud.workspace.visible,"close works during presentation")
	world._load_game(true)
	check(int(rt.state.revision)==previous_revision+1,"closing animation preserves committed result")
	world.hud.open_growth("emblems")
	for i: int in range(3): await process_frame
	view=world.hud.workspace.find_child("GrowthView",true,false)
	root.size=Vector2i(854,480)
	for i: int in range(3): await process_frame
	world.hud._fit_hud()
	var corner: Vector2 = root.get_final_transform()*world.hud.workspace.get_global_transform_with_canvas()*world.hud.workspace.size
	check(corner.x<=855 and corner.y<=481,"Android landscape workspace fits")
	rt.rerolls["eva"]=[95.0,3.0,2.0]
	view._select("paagrio")
	check(rt.rerolls.is_empty(),"changing emblem tab restores base odds")
	rt.rerolls["paagrio"]=[95.0,3.0,2.0]
	world.hud.open_growth("guardians")
	check(rt.rerolls.is_empty(),"leaving emblem section restores base odds")
	world.hud._close_workspace()
	check(rt.rerolls.is_empty(),"closing resets session odds")
	world.hud.open_growth("guardians")
	await process_frame
	check(world.hud.workspace.find_child("GuardianNode_source523_2022",true,false)!=null,"guardian nodes reachable")
	var selection_node: Dictionary=rt.node("source523_2042")
	world.inventory["수호석"]=5
	check(act("activate",selection_node.id).ok,"UI source card attempt starts")
	world.hud.open_growth("guardians")
	for i: int in range(4): await process_frame
	view=world.hud.workspace.find_child("GrowthView",true,false)
	var waiting_revision: int=int(rt.state.revision)
	await create_timer(.2).timeout
	check(view.card_faces.size()==3 and not rt.state.pending.is_empty(),"multiple cards wait for user input")
	check(int(rt.state.revision)==waiting_revision and world.inventory["수호석"]==5,"waiting cannot auto select or charge")
	var losing_card: int=(int(rt.state.searches[selection_node.id].winner)+1)%3
	tap(view.find_child("GuardianCard_"+str(losing_card),true,false))
	for i: int in range(3): await process_frame
	var card_confirm: Control=view.find_child("GrowthConfirm",true,false)
	check(card_confirm!=null and view.scroll.get_global_rect().has_point(card_confirm.get_global_rect().get_center()),"card confirmation visible after layout at Android landscape size")
	tap(card_confirm)
	for i: int in range(4): await process_frame
	check(rt.state.searches[selection_node.id].failed.has(losing_card),"native card tap resolves selected card")
	check(view.card_faces.size()==3 and view.card_faces[losing_card].failed,"failed result retains multiple-card context")
	check(world.inventory["수호석"]==4,"card selection does not charge twice")
	world._load_game(true)
	check(rt.state.searches[selection_node.id].failed.has(losing_card),"UI-selected failed card survives reload")
	check(act("activate",selection_node.id).ok,"retry pays once for remaining options")
	world.hud.open_growth("guardians")
	for i: int in range(4): await process_frame
	view=world.hud.workspace.find_child("GrowthView",true,false)
	check(view.find_child("GuardianCard_"+str(losing_card),true,false).disabled,"failed card disabled after retry/reload")
	var winning_card: int=int(rt.state.searches[selection_node.id].winner)
	tap(view.find_child("GuardianCard_"+str(winning_card),true,false))
	for i: int in range(3): await process_frame
	tap(view.find_child("GrowthConfirm",true,false))
	for i: int in range(4): await process_frame
	check(rt.state.nodes.has(selection_node.id) and view.card_faces[winning_card].success,"native chosen winner opens node with result in context")
	var successful_revision: int=int(rt.state.revision)
	tap(view.find_child("GuardianCard_"+str(winning_card),true,false))
	check(int(rt.state.revision)==successful_revision and world.inventory["수호석"]==3,"result grid cannot select or spend again")
	var durable: String = FileAccess.get_file_as_string(world.save_path())
	var damaged: Dictionary = JSON.parse_string(durable)
	damaged.growth.schema=999
	var file := FileAccess.open(world.save_path(),FileAccess.WRITE)
	file.store_string(JSON.stringify(damaged)); file.close()
	world._load_game(true)
	check(world.equipment_collections.save_blocked,"future growth schema protects existing file")
	check(world._save_game(true)!=OK,"autosave blocked after rejected growth load")
	file=FileAccess.open(world.save_path(),FileAccess.WRITE)
	file.store_string(durable); file.close()
	world._load_game(true)
	check(not world.equipment_collections.save_blocked,"valid reload recovers save protection")
	world.queue_free()
	await process_frame
	print("GROWTH_RESULT ",JSON.stringify({"checks":checks,"failures":failures}))
	quit(0 if failures.is_empty() else 1)
