extends "res://tests/ai_users_test.gd"
## The actors, motion and controls are production. Only collision geometry,
## the local clock and the save failure are fixtures.

func run() -> void:
	root.size=Vector2i(1280,720)
	var w: TwilightWorld=load("res://Main.tscn").instantiate()
	root.add_child(w)
	w.set_process(false)
	w.save_timer=-100000
	check(QA.enter_game(w),"enter isolated Main")
	await QA.wait_for_aden_source(self,w)
	if w.current523_aden_play_active:w.close_current523_aden_play(false)
	w.player.set_physics_process(false)
	w.field_population.set_process(false)
	w._clear_monsters()
	var original: Variant=w.field_map
	w.field_map=OpenField.new()
	w.player.global_position=Vector2(1600,1600)
	w.rng.seed=404
	w.ai_users.state.now_override=1700000000
	w.ai_users.on_map_changed()
	await exercise(w)
	w.ai_users.siege.detach()
	w.ai_users.clear_actors()
	w.field_map=original
	w.queue_free()
	await process_frame
	print("KENT_SIEGE_RESULT ",JSON.stringify({"checks":checks,"failures":failures}))
	quit(0 if failures.is_empty() else 1)

func verify(ok: bool,label: String) -> bool:
	check(ok,label)
	return ok

func press(w: Node, key: String, cancel: bool=false) -> void:
	w.hud.open_ai_users()
	for frame: int in 3:await process_frame
	var panel: Node=w.hud.workspace.find_child("AiUserPanel",true,false)
	if not verify(panel!=null,"AI user panel"):return
	var button: Button=panel.find_child(key,true,false)
	if not verify(button!=null and not button.disabled,"action "+key):return
	panel.scroll_host.ensure_control_visible(button)
	await process_frame
	var point: Vector2=button.get_global_transform_with_canvas()*(button.size*0.5)
	for down: bool in [true,false]:
		var touch:=InputEventScreenTouch.new()
		touch.index=6
		touch.position=point
		touch.pressed=down
		touch.canceled=cancel and not down
		root.push_input(touch,true)
		await process_frame
	if cancel:w.hud._close_workspace()

func exercise(w: Node) -> void:
	var service: RefCounted=w.ai_users
	var siege: RefCounted=service.siege
	var start: Vector2=w.player.global_position
	var charges: Array=[w.gold,w.experience,service.state.state.player.duplicate()]
	await press(w,"SiegeStart",true)
	check(not siege.active(),"cancel start")
	w.equipment_collections.test_save_writer=func(_path: String,_payload: Dictionary)->Error:return ERR_CANT_CREATE
	await press(w,"SiegeStart")
	w.equipment_collections.test_save_writer=Callable()
	check(not siege.active() and w.player.global_position==start,"failed entry preserves position")
	await press(w,"SiegeStart")
	if not verify(siege.mounted and is_instance_valid(siege.target) and service.actors.size()==4,"start from AI user panel"):return
	check(siege.run.stage=="gate" and w.player.global_position!=start,"move to siege")
	var ally: Node=service.actors[siege.run.members[0]]
	var guard: Node=service.actors[siege.run.members[2]]
	for actor: Node in service.actors.values():actor.set_physics_process(false)
	ally._think()
	guard._think()
	check(ally.foe==siege.target and guard.foe_kind=="ai","gate attacker and active guard")
	check(not service.on_player_hits_ai(ally) and service.on_player_hits_ai(guard),"sides")
	var away: Vector2=guard.foe.global_position
	guard.global_position=away+Vector2(15,0)
	var original_hp: int=guard.foe.hp
	for i in 20:
		guard._on_strike(guard.motion.sequence)
		if guard.foe.hp<original_hp:break
	check(guard.foe.hp<original_hp,"defender lands a strike")
	check(ally.foe==siege.target and ally.foe_kind=="monster","defense does not redirect the assigned objective")
	ally.global_position=siege.target.global_position-Vector2(25,0)
	for i in 120:
		ally._on_strike(ally.motion.sequence)
		if siege.target.dead:break
	check(siege.target.dead,"allied AI destroys gate")
	service.tick(0.1)
	if not verify(siege.run.stage=="tower" and is_instance_valid(siege.target),"tower follows gate"):return
	var saved: Dictionary=JSON.parse_string(JSON.stringify(service.export_state()))
	service.import_state(saved)
	service.tick(0.1)
	if not verify(siege.mounted and siege.run.stage=="tower" and service.actors.size()==4 and is_instance_valid(siege.target),"re-enter tower with exactly four participants"):return
	for actor: Node in service.actors.values():actor.set_physics_process(false)
	w.player.global_position=siege.target.global_position-Vector2(25,0)
	w._select_monster(siege.target)
	for i in 120:
		w._resolve_normal_attack(siege.target,"melee")
		if siege.target.dead:break
	service.tick(0.1)
	if not verify(siege.run.stage=="crown" and not is_instance_valid(siege.target),"player breaks tower, no loot drop"):return
	await press(w,"SiegeCrown")
	if not verify(siege.run.stage=="defend","touch crown at tower"):return
	service.state.now_override+=14
	service.tick(0.1)
	check(siege.active(),"hold not yet complete")
	service.state.now_override+=1
	service.tick(0.1)
	check(not siege.active() and siege.result.get("outcome")=="win" and w.player.global_position==start,"hold then return")
	check(charges==[w.gold,w.experience,service.state.state.player],"no PvP ledger, loot or XP side effects")
	var persisted: Dictionary=JSON.parse_string(FileAccess.get_file_as_string(w.save_path()))
	check(persisted.get("ai_users",{}).get("kent_siege",{}).get("last",{}).get("outcome")=="win","durable victory")
	await press(w,"SiegeStart")
	service.state.now_override+=301
	service.tick(0.1)
	check(not siege.active() and siege.result.get("outcome")=="loss" and service.actors.is_empty(),"timeout and cleanup")
	service.tick(0.1)
	check(service.actors.size()==int(STATE.rule("population","per_field",5)),"ambient population resumed")
	await press(w,"SiegeStart")
	await press(w,"SiegeLeave")
	check(not siege.active() and w.player.global_position==start,"abandon from panel")
