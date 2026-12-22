extends SceneTree
## Real Main + original pack + original main UI pack: a saved death shows the
## original 사망 패널티 popup (DeathPenalty_Popup_Recovery) after the original
## ConstantData DeathPenaltyPopupShowDelay, filled from the death runtime's
## record; its 재시작 revives through runtime.resurrect(). An unsaved death keeps
## the TWILIGHT retry overlay. Without the UI pack only the static parts run.
const QA=preload("res://tests/qa_class_selection.gd")
const NamedTree=preload("res://scripts/ui/original_ui/source_main_named_tree.gd")
const DeathPopup=preload("res://scripts/ui/original_ui/source_main_death_popup.gd")
const PRESENCE=preload("res://tests/pack_presence.gd")
const FRESH=preload("res://tests/support/fresh_start.gd")
## Time the original map and main UI get to open in the background (the
## reference run opens both in a few seconds; a stalled boot fails instead of
## skipping).
const OPEN_MSEC: int=180000
var failures: Array[String]=[]
var checks: int=0
var evidence: Dictionary={}
var aside: Dictionary={}
var pack_ran: bool=false
## Item loss on death: the death rules' item match (source_rules.matches_item)
## accepts no 523 item ("m523:item:<ID>"), so no item can be lost and the
## item part of the popup cannot be shown. Reported as a partial, not a pass;
## whether item loss is switched on is left to the user.
var item_part: bool=false

func _initialize() -> void:run.call_deferred()

func check(value: bool, label: String) -> bool:
	checks+=1
	if not value:
		failures.append(label)
		printerr("SOURCE_DEATH_POPUP_FAIL ",label)
	return value

func frames(count: int=3) -> void:
	for i: int in range(count):await process_frame

func touch(at: Vector2, pressed: bool) -> void:
	var event:=InputEventScreenTouch.new()
	event.index=0;event.position=at;event.pressed=pressed
	root.push_input(event,true)

func tap(at: Vector2) -> void:
	touch(at,true);await process_frame
	touch(at,false);await frames(4)

func node_of(popup: RefCounted, suffix: String) -> Node:
	var located: Dictionary=NamedTree.locate(popup.scene(),popup.last_result.out,suffix)
	return located.player.source_nodes.get(located.offset) if located.get("ok",false) else null

func shown(popup: RefCounted, suffix: String) -> bool:
	var node: Node=node_of(popup,suffix)
	return node is CanvasItem and (node as CanvasItem).is_visible_in_tree()

func button_center(popup: RefCounted, suffix: String) -> Vector2:
	var node: Node=node_of(popup,suffix)
	if node==null or not node.has_meta("source_button"):return Vector2.INF
	var area: Control=node.get_meta("source_button")._input_area
	return area.get_global_transform_with_canvas()*(area.size*0.5)

func text_of(popup: RefCounted, suffix: String) -> String:
	var node: Node=node_of(popup,suffix)
	if node==null or not node.has_meta("source_text"):return ""
	return str(node.get_meta("source_text").original_options.get("text",""))

func run() -> void:
	check(DeathPopup.TEXT_DEFENSE % 5.0=="손실 방어 5.0%","UIText 43432 손실 방어 {0:.1f}% format")
	check(DeathPopup._loss_text(335623,6000000)=="-335623 (5.6%)","loss text follows the original sample -N (x.x%)")
	root.size=Vector2i(1280,720)
	# A new living character, not whatever save an earlier check left.
	aside=FRESH.set_aside()
	check(not aside.has("error"),"the profile's earlier save is set aside: %s" % str(aside.get("error","")))
	var world=load("res://Main.tscn").instantiate()
	root.add_child(world)
	world.save_timer=-100000
	if not check(QA.enter_game(world),"real Main class confirmation"):await finish(world);return
	var service=world.death_recovery
	print("SOURCE_DEATH_POPUP_STAGE entered")
	# With the original pack, the original map and main UI open in the
	# background: wait (bounded) until both are there.
	var open_started: int=Time.get_ticks_msec()
	if PRESENCE.definitions():
		while Time.get_ticks_msec()-open_started<OPEN_MSEC and not (is_instance_valid(world.hud.get("original_main_ui_controller")) and world.current523_aden_source_active()):
			await process_frame
		check(is_instance_valid(world.hud.get("original_main_ui_controller")) and world.current523_aden_source_active(),"with the pack the original map and main UI open within %d s (controller %s, map %s, %s)" % [OPEN_MSEC/1000,is_instance_valid(world.hud.get("original_main_ui_controller")),world.current523_aden_source_active(),str(world.loading_readiness())])
	evidence["open_ms"]=Time.get_ticks_msec()-open_started
	check(FRESH.start_problem(world).is_empty(),"starts with a new living character in the start village: %s" % FRESH.start_problem(world))
	world.set_process(false)
	world.player.set_physics_process(false)
	for actor: Node in get_nodes_in_group("monsters"):actor.set_physics_process(false);actor.set_process(false)
	if world.get("field_population")!=null:world.field_population.set_process(false)
	var controller: Variant=world.hud.get("original_main_ui_controller")
	var installed: bool=is_instance_valid(controller) and service._original_popup_available()
	evidence["ui_pack"]=installed
	evidence["controller"]=is_instance_valid(controller)
	evidence["main_pack"]=is_instance_valid(controller) and controller.get("_pack")!=null
	evidence["scope_pack"]=DeathPopup.pack()!=null
	check(DeathPopup.show_delay()==2.0 or not service.source.ready,"ConstantData 11091 DeathPenaltyPopupShowDelay is 2000 ms")
	if not installed:
		check(not PRESENCE.definitions(),"with the pack the original death popup is available")
		evidence["actual"]="no original pack: actual Main popup part skipped"
		await finish(world);return
	pack_ran=true
	check(service.source.ready,"real pinned523 source rules")
	world.level=35;world.exp_need=world.EXP_PROGRESSION.table_requirement(35);world.experience=int(world.exp_need/2)
	# An eligible original equipment item to lose (as death523_main_test).
	var record: Dictionary={}
	var stages: Dictionary={"rows":0,"source":0,"droppable":0,"not_test":0,"equipment":0,"single_variant":0,"not_held":0}
	for candidate: Dictionary in world.catalog_db.get("아이템",[]):
		var sid: String=str(candidate.get("sourceId",""))
		var item_name: String=str(candidate.get("name",""))
		stages.rows+=1
		if not service.source.matches_item(candidate,sid):continue
		stages.source+=1
		if not bool(service.source.items[sid].IsDroppable):continue
		stages.droppable+=1
		if bool(service.source.items[sid].TestItem):continue
		stages.not_test+=1
		if world._enhancement_kind_for_record(candidate).is_empty():continue
		stages.equipment+=1
		if int(world.catalog_item_variant_count.get(item_name,0))!=1:continue
		stages.single_variant+=1
		if world.inventory.has(item_name):continue
		stages.not_held+=1
		record=candidate;break
	evidence["fixture_search"]=stages
	item_part=not record.is_empty()
	for id: String in world.item_instances:world.item_instances[id].locked=true
	if item_part:
		world.inventory[str(record.name)]=1
		world.item_instances["910001"]={"name":str(record.name),"record":record.duplicate(true),"level":0}
	world.next_item_instance_id=910002
	service.policy.item_loss_percent=100.0 # Explicit deterministic fixture.
	service.item_loss_override=100.0 # Also over the original Experience.DropRate.
	# A walkable foot where the death policy applies penalties (not exempt).
	var danger: Vector2=Vector2.INF
	var origin: Vector2=world.player.global_position
	print("SOURCE_DEATH_POPUP_STAGE search")
	for radius: int in range(0,3072,192):
		for step: int in range(8):
			var angle: float=TAU*float(step)/8.0
			var point: Vector2=origin+Vector2.from_angle(angle)*float(radius)
			if not world._is_walkable_world(point):continue
			world.player.global_position=point
			if not bool(service.death_policy().exempt):danger=point;break
		if danger.is_finite():break
	world.player.global_position=origin
	evidence["danger"]=[danger,world.active_map_id]
	print("SOURCE_DEATH_POPUP_STAGE found ",danger)
	if not check(danger.is_finite(),"real unsafe walkable foot"):await finish(world);return
	world.player.global_position=danger
	# --- A: PvE death with an item loss, after the original delay.
	world.hp=1
	var experience_before: int=world.experience
	world._on_player_poison_tick(2)
	check(service.blocked() and service.pending.is_empty(),"lethal tick saves the death")
	check(not controller.death_popup_is_open() and not is_instance_valid(service.death_overlay),"nothing pops up at the moment of death")
	await create_timer(1.2).timeout
	check(not controller.death_popup_is_open(),"still hidden before 2 seconds")
	await create_timer(1.2).timeout
	await frames()
	if not check(controller.death_popup_is_open(),"original popup opens after the 2 second delay (%s)" % str(world.hud.original_main_ui_status.get("death_popup",{}))):await finish(world);return
	check(not is_instance_valid(service.death_overlay),"no TWILIGHT overlay over a saved death")
	var popup: RefCounted=controller.death_popup()
	var m: Dictionary=popup.last_result.model
	var entry: Dictionary=service.state.records[-1]
	evidence["pve"]={"model":m.duplicate(),"picture":popup.last_result.picture}
	(evidence.pve.model as Dictionary).erase("item")
	check(popup.scene().source_member==DeathPopup.ROOT,"scene is DeathPenalty_Popup_Recovery")
	check(int(m.exp_lost)==int(entry.exp) and int(entry.exp)>0 and world.experience==experience_before-int(entry.exp),"experience row is the recorded loss")
	check(text_of(popup,"Desc/Text_Before/Text_Result")==DeathPopup._loss_text(int(entry.exp),world.exp_need),"Text_Before shows -N (x.x%%) of the recorded loss: %s" % text_of(popup,"Desc/Text_Before/Text_Result"))
	check(not shown(popup,"Desc/Text_After") and not shown(popup,"Desc/Txt_Defrnse") and not shown(popup,"Desc/Txt_Loss"),"no reduction: no after value, 손실 방어 or 추가 손실")
	if item_part:
		check(str(entry.item.get("id",""))=="910001" and shown(popup,"ItemInfo/DP_Slot01") and popup.last_result.picture,"lost item fills DP_Slot01 with its original picture")
		check(not shown(popup,"DP_Slot01/Fx_Item_Defense_Layout") and node_of(popup,"DP_Slot02")==null,"plain loss: no Fx layer, unused slots absent")
	else:
		check(entry.get("item",{}).is_empty() and node_of(popup,"DP_Slot01")==null,"no item is lost: the popup shows no item slot")
	check(not shown(popup,"Restart/Opponent"),"PvE death hides 공격한 대상")
	check(shown(popup,"Btn_Restart_Center") and not shown(popup,"Btn_Restart") and not shown(popup,"Btn_Request") and not shown(popup,"Btn_Observer_Center"),"only the centre 재시작 is offered")
	check(shown(popup,"Text_Info") and not shown(popup,"Text_Info_Exception") and not shown(popup,"Text_Info_Ziggurat"),"24시간 보관 notice; no safety-zone or ziggurat line")
	check(not shown(popup,"Nd_Tooltip"),"help tooltip starts closed")
	await tap(button_center(popup,"Btn_HelpBox"))
	check(controller.death_popup_is_open() and controller.death_popup().last_result.tooltip and shown(controller.death_popup(),"Nd_Tooltip"),"screen tap on help opens the original tooltip")
	popup=controller.death_popup()
	var spawn: Vector2=world._spawn_position()
	var restart_at: Vector2=button_center(popup,"Btn_Restart_Center")
	await tap(restart_at)
	check(service.blocked() and controller.death_popup_is_open() and not controller.death_popup().last_result.tooltip,"with the tooltip open, a tap anywhere first closes it (original full-screen Btn_Top)")
	popup=controller.death_popup()
	await tap(button_center(popup,"Btn_Restart_Center"))
	evidence["restart"]={"at":restart_at,"action":popup.last_action,"blocked":service.blocked(),"equipped":world.equipped_items.size()}
	# On an open 523 field the original restarts in the Land's restart village
	# (Locations [리스타트 좌표] + TerritoriesVillage); elsewhere at the start point.
	var restarted_in_village: bool=bool(world.get("current523_aden_play_active")) and world.field_map.is_safe(world.player.global_position)
	check(not service.blocked() and world.hp>0 and (world.player.global_position==spawn or restarted_in_village),"screen tap on 재시작 revives at the start point (523: restart village %s)" % restarted_in_village)
	check(not controller.death_popup_is_open(),"popup closes after the revival")
	# --- B: PvP death by an AI user with a death-stat reduction.
	var reduced: bool=_death_stat_fixture(world,service)
	world.player.global_position=danger
	world.hp=1
	service.popup_delay_override=0.0
	service.pvp_killer="테스트유저";service.pvp_killer_clan="테스트혈맹"
	world._on_player_poison_tick(2)
	service.pvp_killer="";service.pvp_killer_clan=""
	await frames()
	entry=service.state.records[-1]
	check(bool(entry.get("pvp",false)) and str(entry.get("pvp_killer_clan",""))=="테스트혈맹","PvP record keeps the killer and clan")
	if check(controller.death_popup_is_open(),"PvP death opens the popup"):
		popup=controller.death_popup();m=popup.last_result.model
		check(shown(popup,"Restart/Opponent") and text_of(popup,"Opponent/Text_Name")=="테스트유저" and text_of(popup,"Opponent/Text_ClanName")=="테스트혈맹","공격한 대상 shows the AI user and clan")
		check(node_of(popup,"DP_Slot01")==null,"PvP: experience only, no item slot")
		if check(reduced,"a death-stat reduction applies to the fixture"):
			check(int(entry.get("exp_base",-1))>int(entry.exp),"record keeps the loss before the reduction")
			check(shown(popup,"Desc/Text_After") and text_of(popup,"Desc/Text_After/Text_Result")==DeathPopup._loss_text(int(entry.exp),world.exp_need) and text_of(popup,"Desc/Text_Before/Text_Result")==DeathPopup._loss_text(int(entry.exp_base),world.exp_need),"before/after values of the reduced loss")
			check(shown(popup,"Desc/Txt_Defrnse") and text_of(popup,"Desc/Txt_Defrnse")==DeathPopup.TEXT_DEFENSE % float(entry.death_stat_policy.exp_reduction),"손실 방어 shows the reduction")
			check(popup.last_result.clip=="Fx_Defense","Fx_Defense plays for the reduced loss")
		var started: int=Time.get_ticks_usec()
		controller.try_open_death_popup(service)
		evidence["reopen_ms"]=(Time.get_ticks_usec()-started)/1000.0
		popup=controller.death_popup()
		evidence["pvp"]={"exp":entry.exp,"exp_base":entry.get("exp_base",null),"reduction":m.reduction,"clip":popup.last_result.clip}
		await tap(button_center(popup,"Btn_Restart_Center"))
		check(not service.blocked() and not controller.death_popup_is_open(),"PvP popup 재시작 revives")
	# --- C: an unsaved death keeps the TWILIGHT retry overlay.
	world.player.global_position=danger
	world.hp=1
	world.equipment_collections.test_save_writer=func(_path: String,_data: Dictionary) -> Error: return ERR_CANT_CREATE
	world._on_player_poison_tick(2)
	await frames()
	check(not service.pending.is_empty() and is_instance_valid(service.death_overlay) and not controller.death_popup_is_open(),"save failure shows the retry overlay, not the popup")
	world.equipment_collections.test_save_writer=Callable()
	service.begin_death("저장 재시도")
	await frames()
	check(service.pending.is_empty() and controller.death_popup_is_open() and not is_instance_valid(service.death_overlay),"retry success replaces the overlay with the popup")
	await finish(world)

## Wears one source equipment item (as death_stats() reads equipped_items)
## and gives its native row a death stat, so the death runtime's own
## reduction applies. Fixture on loaded data only. True when it applies.
func _death_stat_fixture(world: Node, service: Object) -> bool:
	for candidate: Dictionary in world.catalog_db.get("아이템",[]):
		var sid: String=str(candidate.get("sourceId",""))
		var item_name: String=str(candidate.get("name",""))
		var key: String=service.source.death_stat_item_id(candidate,sid)
		if key.is_empty() or bool(service.source.items[key].TestItem) or world._enhancement_kind_for_record(candidate).is_empty() or int(world.catalog_item_variant_count.get(item_name,0))!=1 or world.inventory.has(item_name):continue
		world.inventory[item_name]=1
		world.item_instances["910002"]={"name":item_name,"record":candidate.duplicate(true),"level":0,"locked":true}
		world.equipped_items["death_popup_fixture"]={"name":item_name,"instance_id":"910002"}
		service.source.item_death_stats[key]=10
		break
	var stats: Dictionary=service.death_stats()
	evidence["death_stats"]=stats
	return float(stats.get("exp_reduction",0.0))>0.0

func finish(world: Node) -> void:
	if is_instance_valid(world):world.queue_free()
	await process_frame
	FRESH.restore(aside)
	var result: Dictionary=PRESENCE.partial({"checks":checks,"failures":failures,"evidence":evidence},pack_ran,"original death popup on actual Main")
	if pack_ran and not item_part:
		result["skipped"]=true
		result["skip_reason"]="partial: item loss part not run (the death rules match no 523 item ID, so no item can be lost; switching item loss on is the user's decision)"
	print("SOURCE_DEATH_POPUP_RESULT ",JSON.stringify(result))
	quit(0 if failures.is_empty() else 1)
