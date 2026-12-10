extends "res://tests/source_inventory_controls_main_test.gd"
## Run in an isolated user directory with the pinned 523 definitions, UI46,
## and an installed S32/TI2 Giran slice and world-links pack. The production
## local Tower runs on this field. The final kill uses a controlled actor.
const CHALLENGE := "Nd_TowerInfo_All/Nd_Challenge/Btn_Challenge"
const LOADING = preload("res://scripts/boot/dungeon_loading.gd")
const IDENTITY = preload("res://scripts/ui/source523_item_identity.gd")

func result_marker() -> String:
	return "TOWER_CLEAR_MAIN_RESULT"

## The local Tower clear needs the original definitions, UI pack and current
## field: without them (the core gate) nothing pack-only runs and the marker
## says so (tests/pack_presence.gd), never a pass.
func fallback() -> void:
	pass
func pack_part_ran(source: String) -> bool: return not source.is_empty()
func pack_part() -> String: return "local Trial Tower challenge, clear and recovery on actual Main"
func pack_part_other() -> String: return "TWILIGHT_INVENTORY_CONTROLS_DEFINITIONS"

func exact(archive: String) -> void:
	await QA.wait_for_aden_source(self,w)
	controller=h.original_main_ui_controller
	if not ck(w.current523_aden_source_active() and is_instance_valid(controller),"actual current source field and HUD are active"): return
	if not ck(OS.get_environment("TWILIGHT_PATCH523_CONTENT")==archive,"the original definitions were supplied before Main boot"): return
	var loaded: Dictionary=w.source_dungeons.load_configured()
	if not ck(loaded.get("ok",false) and SOURCE.identity().get("source_sha256")==SOURCE.SOURCE_SHA,"pinned 523 dungeon projection is loaded"): return
	var stage: Dictionary=w.source_dungeons.stage("tower",4)
	if not ck(stage.get("goals",[]).size()==1 and int(stage.goals[0].row.Amount)==42,"original normal floor 1 requires 42 kills"): return
	if not ck(w.source_dungeons.tower_entry_cost(false).get("BaseTryCurrencyCost")==10,"original challenge fee is 10"): return
	_objective_item_names()
	w.level=70
	w.ain_service.blessing=50
	var hp_cap: int=w._effective_max_hp()
	var mp_cap: int=w._effective_max_mp()
	var injured_hp: int=maxi(1,hp_cap-40)
	var injured_mp: int=maxi(0,mp_cap-25)
	w.hp=injured_hp
	w.mp=injured_mp
	var home: Dictionary=w.orim_current_land()
	if not ck(w._save_game(true)==OK,"initial test character saves on the source field"): return
	var admission: Dictionary=w.source_dungeon_runs.check(4)
	# 시련의 탑 is closed (사용자 결정 2026-12-10, trial_tower_closed.gd): no
	# floor begins, so the clear and its recovery below cannot run.
	if preload("res://scripts/dungeons/trial_tower_closed.gd").CLOSED:
		ck(not admission.get("ok",true) and admission.get("reasons",[])==[preload("res://scripts/dungeons/trial_tower_closed.gd").REASON],"the closed tower admits no floor: "+str(admission.get("reasons",[])))
		return
	if not ck(admission.get("ok",false),"normal local floor is available: "+str(admission.get("reasons",[]))): return

	h._open_source_dungeons("tower",0,"source_dungeons","던전")
	await frames()
	var window: RefCounted=controller.dungeon_window()
	if not ck(window!=null and window.is_open() and window.trial_list and h.original_main_ui_status["dungeon_window"].get("handled",false),"authored Trial selection opened"): return
	var list: Node=window._list_content(window._scene,window.node_keys(),"Mission_Dungeon_Trial/ListView_Daily")
	# Only the 시련의 탑 row: no Trial Dungeon (시련 던전) host exists here
	# (acquisition treats its place as closed; the window builds one row).
	if not ck(is_instance_valid(list) and list.get_child_count()==1,"authored Trial Tower row"): return
	var tower_row: Node=list.get_child(0)
	var hit: Control
	for node: Node in tower_row.source_nodes.values():
		if not node.has_meta("source_button"): continue
		hit=area(node)
		if hit!=null: break
	if not await tap(hit,"authored Trial Tower row"): return
	if not await tap(button(window,CHALLENGE),"authored normal floor challenge"): return
	var dialog: Control=h.get_node_or_null("Root/TwilightConfirmation")
	if not ck(is_instance_valid(dialog),"challenge confirmation is open"): return
	if not await tap(dialog.confirm_button,"authored confirm challenge"): return
	var deadline := Time.get_ticks_msec()+15000
	while is_instance_valid(get_first_node_in_group(LOADING.GROUP)) and Time.get_ticks_msec()<deadline:
		await process_frame
	await frames()
	var run: Dictionary=w.source_dungeon_runs.state.active
	var notice: String=h.workspace.find_child("SourceDungeonView",true,false).notice.text
	if not ck(run.get("host_kind")=="twilight_local" and int(run.get("stage_id",0))==4 and w.ain_service.blessing==40 and w.orim_current_land()==home,"existing local host deducts one attempt without transporting: "+notice): return
	ck(w.hp==injured_hp and w.mp==injured_mp,"entry does not grant recovery")
	h._close_workspace()
	await frames()

	var goal: String=str(int(stage.goals[0].row.ID))
	for i: int in range(41): w._queue_dungeon_event("kill","tower-clear-fixture:%d" % i,0)
	if not ck(int(w.source_dungeon_runs.state.active.counts[goal])==41 and w.hp==injured_hp and w.mp==injured_mp,"goal progress through 41 admitted test events does not recover vitals"): return
	var before_clear: String=hash_file()
	var target: TwilightMonster=w.MONSTER_SCENE.instantiate()
	w.monsters_root.add_child(target)
	if not ck(target.setup({"name":"tower_clear_fixture","hp":1,"lv":1},w.player,w,null),"controlled last monster uses the real scene"): return
	target.set_physics_process(false)
	target.global_position=w.player.global_position
	target.died.connect(w._source_dungeon_kill)
	w.equipment_collections.test_save_writer=func(_path: String,_data: Dictionary)->Error: return ERR_CANT_CREATE
	target.take_damage(target.hp+1,false,"melee")
	w.equipment_collections.test_save_writer=Callable()
	target.free()
	var active: Dictionary=w.source_dungeon_runs.state.active
	ck(active.get("status")=="active" and int(active.counts[goal])==41 and w.pending_dungeon_events.size()==1,"denied final save leaves the dead monster's goal retryable")
	ck(w.hp==injured_hp and w.mp==injured_mp and hash_file()==before_clear,"denied final save preserves both live vitals and the saved bytes")
	if not ck(w.source_dungeon_action("retry").ok and w.source_dungeon_runs.state.active.get("status")=="cleared","production retry of the last death reaches the source goal"): return
	var saved: Dictionary=JSON.parse_string(FileAccess.get_file_as_string(w.save_path()))
	print("TOWER_VITALS ",JSON.stringify({"before":[injured_hp,injured_mp],"after":[w.hp,w.mp],"maximum":[hp_cap,mp_cap],
		"saved":[saved.get("hp"),saved.get("mp")],"goal_count":w.source_dungeon_runs.state.active.counts[goal]}))
	ck(w.hp==hp_cap and w.mp==mp_cap,"success restores both vitals to their effective caps")
	ck(saved.source_dungeon523.active.status=="cleared" and int(saved.hp)==hp_cap and int(saved.mp)==mp_cap,"clear and recovered vitals share one canonical save")
	var ledger: Dictionary=saved.source_dungeon523
	ck(w.source_dungeon_runs.validate(ledger).is_empty(),"real JSON round-trip accepts the original ordered reward IDs")
	var changed: Dictionary=ledger.duplicate(true)
	var ids: Array=changed.active.grantable_ids
	var first: Variant=ids[0]
	ids[0]=str(int(first))
	ck(not w.source_dungeon_runs.validate(changed).is_empty(),"a string reward ID still fails validation")
	ids[0]=float(first)+0.5
	ck(not w.source_dungeon_runs.validate(changed).is_empty(),"a fractional reward ID still fails validation")
	ids[0]=ids[1]
	ck(not w.source_dungeon_runs.validate(changed).is_empty(),"substituting another valid reward ID still fails validation")

	w._load_game(true)
	await frames()
	ck(not w.source_save_blocked and w.source_dungeon_runs.state.active.get("status")=="cleared" and w.hp==hp_cap and w.mp==mp_cap,"normal load accepts the unclaimed clear and both vitals")
	w.hp=injured_hp
	w.mp=injured_mp
	ck(w.source_dungeon_action("retry").ok and w.hp==injured_hp and w.mp==injured_mp,"second retry cannot recover again")
	var gold: int=w.gold
	var claim: Dictionary=w.source_dungeon_action("claim")
	ck(claim.ok and w.gold==gold+70000 and w.source_dungeon_runs.state.active.is_empty() and w.source_dungeon_runs.state.settled.is_empty(),"existing source reward is granted once and the run closed: "+str(claim))
	var settled: String=hash_file()
	w._load_game(true)
	await frames()
	ck(not w.source_save_blocked and w.source_dungeon_runs.state.active.is_empty(),"normal load accepts the settled save")
	ck(not w.source_dungeon_action("claim").ok and w.gold==gold+70000 and w.hp==injured_hp and w.mp==injured_mp and hash_file()==settled,"claim and replay cannot recover again or pay twice")

## The local ItemCollect objective drop is named by its goal item's original
## table (TrialTowerGoal -> Goal.GoalClassID), exactly as that item's native
## record names it. release_screens_developer_text_main showed the former
## "TWILIGHT 도전 목표물" 16 times in the bag.
func _objective_item_names() -> void:
	var goal_items: Dictionary={}
	for row: Dictionary in w.source_dungeons.data.get("tower",[]):
		for entry: Dictionary in row.goals:
			if entry.type=="ItemCollect": goal_items[int(entry.row.GoalClassID)]=true
	ck(not goal_items.is_empty(),"the original Tower declares ItemCollect goals")
	for id: int in goal_items:
		var name: String=w.LOCAL_TOWER.goal_item_name(id)
		var record: Dictionary=w._find_catalog_item_record(name) if not name.is_empty() else {}
		print("TOWER_GOAL_ITEM ",JSON.stringify({"item_class_id":id,"name":name}))
		ck(not name.is_empty() and name==IDENTITY.original_name(id) and not name.contains("TWILIGHT"),"goal item %d is named by its original table: %s" % [id,name])
		ck(record.get("source")=="twilight_local_dungeon" and not record.has("source_item_class_id") and not name.contains(" · 원본#"),"the local objective definition of %d is a separate stack under that name: %s" % [id,str(record)])
	ck(w._find_catalog_item_record("TWILIGHT 도전 목표물").is_empty(),"the developer-worded objective item is not registered")

func button(window: RefCounted,suffix: String) -> Control:
	var located: Dictionary=TREE.locate(window._scene,window.node_keys(),suffix)
	return area(located.player.source_nodes.get(located.offset)) if located.get("ok",false) else null
