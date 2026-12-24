extends SceneTree
## Actual Main, own wave actors/death callbacks/UI/atomic writer. Wave and pool
## clocks are explicitly accelerated; no original map or manual-play assertion.
const QA=preload("res://tests/qa_class_selection.gd")
var failures: Array[String]=[]
var checks:=0
var not_run: Array[String]=[]

func check(ok: bool, label: String) -> void:
	checks+=1
	if not ok:failures.append(label);printerr("DUNGEON_REMAINING_FAIL: ",label)

func _initialize() -> void:call_deferred("run")

func capture(name: String) -> void:
	var directory:=OS.get_environment("TWILIGHT_DUNGEON_SCREENSHOTS")
	if directory.is_empty() or DisplayServer.get_name()=="headless":return
	DirAccess.make_dir_recursive_absolute(directory);await process_frame;await RenderingServer.frame_post_draw
	check(root.get_texture().get_image().save_png(directory.path_join(name+".png"))==OK,"actual viewport capture")

## The start button enters under the loading cover, so the run stands some
## frames later.
func entered(service: RefCounted) -> void:
	for i: int in 900:
		await process_frame
		if not service.state.active.is_empty() and not service._begin_loading_busy:return

## The separately delivered definition pack and its damaged copy.
func sidecar(world: Node, view: Node) -> void:
	var previous:=OS.get_environment("TWILIGHT_DUNGEON523_PREVIOUS_PACK")
	if not previous.is_empty():view._install_pack(previous)
	view._install_pack(OS.get_environment("TWILIGHT_DUNGEON523_PACK"))
	var restored=world.SOURCE_DUNGEONS.new()
	check(restored.load_pack().ok and restored.orim_actor_types.size()==244 and restored.orim_item_effects.has(231162) and not restored.orim_actor_defs.is_empty(),"latest Drive consumer pack actually installs and loads NPC definitions from persistent default path")
	if not previous.is_empty():check(FileAccess.get_sha256(restored.DEFAULT_MANIFEST.get_base_dir()+"/orim_execution.json.backup."+restored.PREVIOUS_EXECUTION_SHA)==restored.PREVIOUS_EXECUTION_SHA,"previous execution sidecar preserved before latest activation")
	var bad_directory: String="user://invalid-orim-pack";DirAccess.make_dir_recursive_absolute(bad_directory)
	for name: String in ["manifest.json","dungeons.json"]:
		var file:=FileAccess.open(bad_directory.path_join(name),FileAccess.WRITE);file.store_buffer(FileAccess.get_file_as_bytes(OS.get_environment("TWILIGHT_DUNGEON523_PACK").get_base_dir().path_join(name)));file.close()
	var bad:=FileAccess.open(bad_directory.path_join("orim_execution.json"),FileAccess.WRITE);bad.store_string("{}");bad.close()
	check(not restored.load_pack(bad_directory.path_join("manifest.json")).ok and not restored.orim_actor_defs.is_empty(),"corrupt sidecar cannot replace the verified installed definitions")

func pinned(world: Node, item: Dictionary, suffix: String, valid_id: bool = true) -> String:
	var id: int=int(item.row.ID);var name: String=str(item.name)
	world.inventory[name]=int(world.inventory.get(name,0))+1
	world.item_instances[suffix]={"name":name,"level":0,"element":"","element_level":0,"record":{"name":name,"slot":"consumable","source":"lineagem_current523","source_snapshot":"current523","sourceId":"m523:item:"+str(id if valid_id else id+1),"source_item_class_id":id if valid_id else id+1}}
	return name

func run() -> void:
	var world=load("res://Main.tscn").instantiate();root.add_child(world)
	world.set_process(false);world.set_physics_process(false);world.save_timer=-100000.0
	check(QA.enter_game(world),"actual class selection")
	world.player.set_physics_process(false)
	for i in range(6):world.field_population._drain_initial_spawns();await process_frame
	world.field_population.set_process(false)
	for child: Node in world.monsters_root.get_children():child.set_physics_process(false)
	world.level=80;world.gold=5000000;world.inventory["다이아"]=1000;world.ain_service.blessing=500
	var service: RefCounted=world.dungeon_play
	check(world.source_dungeons.ensure_orim() and world.source_dungeons.orim_actor_types.size()==244 and world.source_dungeons.orim_item_effects.has(231162),"real verified typed execution sidecar loaded")
	check(world._save_game(true)==OK,"initial fixture balances saved")
	world.hud.open_source_dungeons()
	var view: Node=world.hud.workspace.find_child("SourceDungeonView",true,false)
	if OS.get_environment("TWILIGHT_DUNGEON523_PACK").is_empty():not_run.append("own dungeon pack installation: needs TWILIGHT_DUNGEON523_PACK")
	else:sidecar(world,view)
	view._refresh()
	view.family.select(2);view.family.item_selected.emit(2)
	check(service.state.settings.enabled==true,"own execution on by default")
	view._play_action("settings")
	var cfg: Dictionary=service.state.settings.duplicate(true);cfg.enabled=true;cfg.live_limit=2;cfg.attempts=2;cfg.token_chance=0
	view.play_settings_text.text=JSON.stringify(cfg);view.play_settings_dialog.confirmed.emit();view.play_settings_dialog.hide()
	if not service.state.settings.enabled:printerr("DUNGEON_REMAINING_DIAGNOSTIC ",view.notice.text)
	check(service.state.settings.enabled and not view.play_buttons.begin.disabled,"own settings saved through actual dialog")
	var ain: int=world.ain_service.blessing;var entry_gems: int=int(world.inventory["다이아"]);view.play_buttons.begin.pressed.emit()
	await entered(service)
	check(service.state.active.get("kind","")=="orim" and world.ain_service.blessing==ain-10 and int(world.inventory["다이아"])==entry_gems,"actual Orim UI start and own single Ain cost")
	if service.state.active.is_empty():world.queue_free();await process_frame;quit(1);return
	var run_id: String=service.state.active.id;var started: int=int(service.state.active.started)
	check(not world.source_dungeon_runs.begin(4).ok,"Tower cannot overlap Orim")
	var gold: int=world.gold
	check(service.buy_buff(71672).ok and world.gold==gold-200000 and service.modifier("move_speed")==25.0,"source preparation cost and own actual speed modifier")
	check(not service.buy_buff(71672).ok and world.gold==gold-200000,"duplicate preparation purchase rejected")
	var gems: int=int(world.inventory["다이아"])
	check(not service.reroll().ok and world.inventory["다이아"]==gems,"nothing to reroll charges nothing")
	service.state.active.orim.pending=1;service._orim_offer()
	check(service.reroll().ok and world.inventory["다이아"]==gems-10 and service.state.active.rerolls==1,"source reroll cost with own configured currency/effect")
	check(service.choose_skill(int(service.state.active.orim.offer[0])).ok and (service.state.active.orim.offer as Array).is_empty(),"a card is taken, so the run goes on")
	service.tick(1.0,started+10)
	check(service.actors.size()>0 and service.actors.size()<=service.ORIM_LIVE_CAP,"actual bounded source-scheduled own actors")
	var target: TwilightMonster=service.actors.values()[0]
	check(target.global_position.is_finite() and world._is_walkable_world(target.global_position),"own actor uses finite validated current-field placement")
	var survivor: TwilightMonster=service.actors.values()[1] if service.actors.size()>1 else null
	var survivor_token: String="";var survivor_hp: int=0
	if survivor!=null:
		survivor.set_physics_process(false);survivor.take_hero_damage(7);survivor_token=str(survivor.get_meta("dungeon_play_token"));survivor_hp=survivor.hp
	var raw: Dictionary=world.source_dungeons.orim_actor_defs[int(target.get_meta("declared_npc"))].row
	check(target.max_hp==int(raw.HP) and target.armor_class==int(raw.AC) and target.magic_resistance==int(raw.MR),"confirmed source HP AC MR override the borrowed visual template")
	var dice_ok:=true;var dice_rng:=RandomNumberGenerator.new();dice_rng.seed=17
	for definition: Dictionary in world.source_dungeons.orim_actor_defs.values():
		for attack: Dictionary in definition.attacks:
			var damage: int=world.DUNGEON_PLAY.roll_attack(attack,dice_rng)
			dice_ok=dice_ok and damage>=int(attack.DiceBonus)+int(attack.DiceCount) and damage<=int(attack.DiceBonus)+int(attack.DiceCount)*int(attack.DiceSpots)
	check(dice_ok,"actual source basic attack dice stay within all243 declared ranges")
	target.set_physics_process(false)
	# Kills of a run are kept in memory and saved together; a failed save keeps
	# them and is tried again.
	var target_token: String=str(target.get_meta("dungeon_play_token"));var exp_kill: int=int(service.state.active.orim.exp)
	world.source_save_blocked=true;target.take_hero_damage(target.hp+1)
	check(service.state.active.events.has(target_token) and int(service.state.active.orim.exp)>exp_kill and service.orim_dirty,"a real actor's death is kept until the next save")
	exp_kill=int(service.state.active.orim.exp)
	service._orim_flush()
	check(not service.pending.is_empty(),"real actor death save failure remains retryable")
	var potions: int=int(world.inventory.get("HP 물약",0));world.inventory["HP 물약"]=potions+3
	world.source_save_blocked=false;service.tick(1.0,started+11)
	check(service.pending.is_empty() and int(service.state.active.orim.exp)==exp_kill and not service.actors.has(target_token),"death retry commits once")
	check(int(world.inventory.get("HP 물약",0))==potions+3,"retry preserves unrelated inventory gained after failed save")
	var saved_events: int=service.state.active.events.size();ain=world.ain_service.blessing
	check(world._save_game(true)==OK,"active wave cursor/issued actors persisted")
	world._load_game(true)
	check(service.state.active.id==run_id and service.state.active.events.size()==saved_events and int(service.state.active.orim.exp)==exp_kill and world.ain_service.blessing==ain,"active Orim progress survives real reload without entry charge")
	for i in range(3):world.field_population._drain_initial_spawns();await process_frame
	world.field_population.set_process(false)
	# The run's own per-frame step puts the saved monsters back.
	for i in 900:
		await process_frame
		service.frame(0.05)
		if service.actors.has(survivor_token):break
	check(survivor_token.is_empty() or (service.actors.has(survivor_token) and service.actors[survivor_token].hp==survivor_hp),"issued live actor HP survives actual save/reload")
	started=int(service.state.active.started)
	service.tick(1.0,started+400)
	var boss: TwilightMonster=null
	for actor: TwilightMonster in service.actors.values():
		actor.set_physics_process(false)
		if actor.get_meta("dungeon_play_role","")=="Boss":boss=actor
	check(boss!=null,"typed final boss priority survives a full local actor cap")
	var badge:=Label.new();badge.text="자체 대체형 · 가속 시계/피해 자동 검증 · 원본 맵 이동 없음";badge.position=Vector2(230,690);badge.z_index=999;world.hud.get_node("Root").add_child(badge)
	await capture("orim-waves-own")
	if boss!=null:
		boss.died.disconnect(world._on_monster_died)
		boss.died.connect(func(dead: TwilightMonster)->void:service.monster_died(dead,started+400);world._on_monster_died(dead))
		boss.take_hero_damage(boss.hp+1)
	check(service.state.active.status=="cleared" and service.state.active.rewards.size()>=5,"actual boss death freezes base plus weighted lucky plan")
	if service.state.active.rewards.is_empty():
		printerr("DUNGEON_REMAINING_DIAGNOSTIC ",service.problem)
		print("DUNGEON_REMAINING_PLAY_RESULT ",JSON.stringify({"checks":checks,"failures":failures}))
		service.cleanup();world.queue_free();await process_frame;quit(1);return
	var damaged: Dictionary=service.state.duplicate(true);damaged.active.rewards[0].row.Amount=999999
	check(not service.valid(damaged).is_empty(),"altered source reward amount rejected")
	# 45b17cd3c: the reward joins the original item's own stack.
	var token_name: String="오림의 증표 · 원본#226862";var before_tokens: int=int(world.inventory.get(token_name,0))
	var planned: Array=service.state.active.rewards.filter(func(row: Dictionary) -> bool:return int(row.row.RewardClassID)==226862).map(func(row: Dictionary) -> int:return int(row.row.Amount))
	var planned_tokens: int=planned.reduce(func(sum: int, amount: int) -> int:return sum+amount,0)
	check(planned.has(350),"the plan holds the original 350 tokens")
	world.source_save_blocked=true;var before_sha:=FileAccess.get_sha256(world.save_path())
	check(not service.claim().ok and int(world.inventory.get(token_name,0))==before_tokens and FileAccess.get_sha256(world.save_path())==before_sha,"failed payout preserves balance and bytes")
	world.source_save_blocked=false;view._update_play();view.play_buttons.claim.pressed.emit()
	check(int(world.inventory.get(token_name,0))==before_tokens+planned_tokens and service.state.active.get("id","")!=run_id and service.state.receipts.is_empty(),"actual UI payout gives the base 350 and the lucky tokens of the plan")
	check(not service.claim().ok,"claimed run cannot replay")
	await capture("orim-claimed-own")
	world._load_game(true)
	check(service.state.active.is_empty() and service.state.receipts.is_empty() and not service.claim().ok,"settlement survives actual reload")
	for i in range(3):world.field_population._drain_initial_spawns();await process_frame
	check(service.begin("orim",2).ok,"second own normal attempt")
	var timeout_start: int=int(service.state.active.started)
	service.tick(1.0,timeout_start+420)
	check(service.state.active.status=="cleared" and service.state.active.success and service.state.active.rewards.size()==world.source_dungeons.stage("orim",2).normal_rewards.size(),"the time limit survived gives the clear reward without care or luck")
	check(service.claim().ok,"survival settlement committed")
	check(not service.begin("orim",2).ok,"normal daily quota persisted")
	var hard: int=int(world.source_dungeon_entries("orim",true)[0].stage.ID)
	check(not service.begin("orim",hard).ok and service.state.active.is_empty(),"the hard stage shares the daily tries")
	gems=int(world.inventory["다이아"])
	check(service.buy_orim_try().ok and int(world.inventory["다이아"])==gems-50 and not service.buy_orim_try().ok and int(world.inventory["다이아"])==gems-50,"one more try is charged for 50 diamonds, not two at once")
	check(service.begin("orim",hard).ok,"the hard stage takes the charged try")
	check(service.stop().ok,"explicit own forfeit")
	view.family.select(4);view.family.item_selected.emit(4)
	gold=world.gold;view.play_buttons.begin.pressed.emit()
	# 2026-11-22: a special dungeon moves into its original Land; off the 523
	# original field (this legacy pack test) it is refused before any charge.
	check(service.state.active.is_empty() and world.gold==gold,"special entry off the original field charges nothing")
	var special_start: int=int(Time.get_unix_time_from_system())
	var group: int=int(world.source_dungeon_entries("special")[0].destinations[0].place.time_groups[0].row.ID)
	view.family.select(5);view.family.item_selected.emit(5)
	var charger: Dictionary={};var charger_index: int=-1
	for i in range(view.rows.size()):
		if int(view.rows[i].group_id)==group and not view.rows[i].item.row.TestItem and int(view.rows[i].item.row.LevelLimitMin)<=world.level:
			charger=view.rows[i];charger_index=i;break
	check(not charger.is_empty(),"source linked recharger available")
	if not charger.is_empty():
		var name:=pinned(world,charger.item,"valid-charge");pinned(world,charger.item,"lookalike-charge",false)
		check(world._save_game(true)==OK,"explicit source physical-item fixtures saved")
		view.listing.select(charger_index);view._select(charger_index)
		world.source_save_blocked=true;view.play_buttons.recharge.pressed.emit()
		check(world.item_instances.has("valid-charge") and int(service.pool(group,special_start).bonus)==0,"failed charger transaction preserves physical item")
		world.source_save_blocked=false;view.play_buttons.recharge.pressed.emit()
		check(not world.item_instances.has("valid-charge") and world.item_instances.has("lookalike-charge") and int(service.pool(group,special_start).bonus)==3600,"actual UI consumes exact ID only and adds3600 seconds")
		pinned(world,charger.item,"cap-charge")
		var original_pool: Dictionary=service.state.pools[str(group)].duplicate(true)
		service.state.pools[str(group)].bonus=int(world.source_dungeons.time_by_id[group].row.MaxRechargeTime)-1800
		check(not service.recharge(int(charger.item.row.ID)).ok and world.item_instances.has("cap-charge"),"independent recharge cap rejects without consumption")
		service.state.pools[str(group)]=original_pool
		world.item_instances.erase("cap-charge");world.inventory[name]=int(world.inventory[name])-1 # remove only the explicit cap fixture.
		gold=world.gold;view.play_buttons.buy_charge.pressed.emit()
		var own_name: String="TWILIGHT · "+str(charger.item.name);var own_id: String=service.own_physical(own_name,int(charger.item.row.ID))
		check(not own_id.is_empty() and world.gold==gold-int(service.state.settings.recharger_price),"actual own-shop UI supplies a distinct playable recharger")
		view.play_buttons.recharge.pressed.emit()
		check(not world.item_instances.has(own_id) and int(service.pool(group,special_start).bonus)==7200,"own recharger uses same verified group effect without impersonating original item")
	await capture("special-time-recharge-own")
	var next_pool: Dictionary=service.pool(group,special_start+86400)
	check(int(next_pool.base)==int(world.source_dungeons.time_by_id[group].row.TimeLimit) and int(next_pool.bonus)==7200,"own reset replenishes base and carries separate bonus")
	# Both event items are retired: they are withheld by name, and a copy left
	# in an old save does nothing.
	var rewards: Array=[]
	for r: Dictionary in world.source_dungeons.stage("orim",2).lucky_rewards:
		if int(r.row.RewardClassID) in [231162,232352]:rewards.append(r)
	var plan: Dictionary=service.reward_plan(rewards)
	check(not rewards.is_empty() and plan.ok and (plan.withheld as Array).size()==rewards.size() and plan.inventory==world.inventory and plan.item_instances==world.item_instances,"retired event rewards are named and withheld")
	for pair: Array in [["TWILIGHT · 드래곤의 성수 (이벤트)",231162],["TWILIGHT · 오림의 장신구 마법 주문서 (이벤트)",232352]]:
		var left: String=str(pair[0]);var left_id: String="old-save-%d" % int(pair[1])
		world.inventory[left]=1
		world.item_instances[left_id]={"name":left,"level":0,"element":"","element_level":0,"record":service.local_item(left,int(pair[1]),1)}
		var exp_before: int=world.experience
		world._on_inventory_item_activated(left+"@@@"+left_id)
		check(world.experience==exp_before and int(world.inventory.get(left,0))==1 and world.item_instances.has(left_id) and service.pending.is_empty(),"a retired copy is neither used nor taken: "+left)
		world.inventory.erase(left);world.item_instances.erase(left_id)
	check(world._scroll_mode("TWILIGHT · 오림의 장신구 마법 주문서 (이벤트) (축복)")=="blessed_orim","blessed and normal source variants remain distinct in enhancement UI")
	var weekly: Dictionary=world.source_dungeons.time_by_id[72]
	var tuesday: int=Time.get_unix_time_from_datetime_string("2026-11-03T19:59:59")
	var clock_service=world.DUNGEON_PLAY.new();clock_service.configure(world,world.source_dungeons)
	check(clock_service.period(weekly,tuesday+1)==clock_service.period(weekly,tuesday)+1,"existing05 KST Wednesday reset boundary in fresh clock fixture")
	check(service.day(1)==int(service.state.day),"saved daily high-water protects against device clock rollback")
	check(world.active_map_id=="aden_world","all execution excludes map transport/collision changes")
	var corrupt: Dictionary=service.state.duplicate(true);corrupt.settings.duration=-1
	check(not service.valid(corrupt).is_empty(),"malformed own settings rejected")
	print("DUNGEON_REMAINING_PLAY_RESULT ",JSON.stringify({"checks":checks,"failures":failures,"not_run":not_run,"scope":"ACTUAL_MAIN_OWN_WAVE_ACTORS_DEATH_UI_ATOMIC_PAYOUT_AND_PHYSICAL_RECHARGE; ACCELERATED_CLOCK_DAMAGE_AND_EXPLICIT_INVENTORY_CAP_FIXTURES; NO_ORIGINAL_MAP_MANUAL_PLAY"}))
	service.cleanup();world.queue_free();await process_frame;quit(0 if failures.is_empty() else 1)
