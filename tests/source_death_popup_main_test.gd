extends SceneTree
## Real Main + original pack + original main UI pack: a saved death shows the
## original 사망 패널티 popup (DeathPenalty_Popup_Recovery) after the original
## ConstantData DeathPenaltyPopupShowDelay, filled from the death runtime's
## record; its 재시작 revives through runtime.resurrect(). An unsaved death keeps
## the TWILIGHT retry overlay. Without the UI pack only the static parts run.
const QA=preload("res://tests/qa_class_selection.gd")
const NamedTree=preload("res://scripts/ui/original_ui/source_main_named_tree.gd")
const DeathPopup=preload("res://scripts/ui/original_ui/source_main_death_popup.gd")
const WindowPrewarm=preload("res://scripts/ui/original_ui/source_window_prewarm.gd")
const MEMORY_PRESSURE=preload("res://scripts/boot/memory_pressure.gd")
const PRESENCE=preload("res://tests/pack_presence.gd")
const FRESH=preload("res://tests/support/fresh_start.gd")
## Time the original map and main UI get to open in the background (the
## reference run opens both in a few seconds; a stalled boot fails instead of
## skipping).
const OPEN_MSEC: int=180000
## The pictures of the popup's three members (114 on 9 pages, 7.8 MB): what the
## 2 second delay has to fit. More than this needs a new measurement.
const MOST_PICTURES: int=120
const MOST_PAGES: int=10
const MOST_BYTES: int=8*1024*1024
## Its script state: a session that has not opened the popup yet.
var popup_script: GDScript=DeathPopup
var failures: Array[String]=[]
var checks: int=0
var evidence: Dictionary={}
var aside: Dictionary={}
var pack_ran: bool=false
## No item is lost on death (user decision 2026-12-24, docs/RULES523_DIFFERENCES_134.md
## 59 and 75). An ordinary droppable 523 equipment item stays in the bag even at a
## forced 100% loss chance, and the popup shows no item slot.
var kept_name: String=""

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
	check(DeathPopup.TEXT_DEFENSE % 5.0=="손실 방어 5.0%" and DeathPopup.TEXT_LOSS % 0.9=="추가 손실 0.9%","UIText 43432 손실 방어 / 43442 추가 손실 {0:.1f}% formats")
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
	# What the loss would take first: unlocked, not worn, droppable by its ItemClass.
	var record: Dictionary={}
	for candidate: Dictionary in world.catalog_db.get("아이템",[]):
		var sid: String=str(candidate.get("sourceId","")).trim_prefix("m523:item:")
		var item_name: String=str(candidate.get("name",""))
		var row: Dictionary=service.source.item(sid)
		if not bool(row.get("IsDroppable",false)) or bool(row.get("TestItem",true)):continue
		if world._enhancement_kind_for_record(candidate).is_empty() or int(world.catalog_item_variant_count.get(item_name,0))!=1 or world.inventory.has(item_name):continue
		record=candidate;break
	if not check(not record.is_empty(),"an ordinary droppable 523 equipment item"):await finish(world);return
	kept_name=str(record.name)
	evidence["kept"]=[kept_name,record.get("sourceId","")]
	for id: String in world.item_instances:world.item_instances[id].locked=true
	world.inventory[kept_name]=1
	world.item_instances["910001"]={"name":kept_name,"record":record.duplicate(true),"level":0}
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
	# --- A: PvE death. Its popup's pictures are cut from the frame after the
	# death on, a slice every frame, never in the frame that opens the popup.
	# How long that takes is the machine's speed (a loaded CI runner needs more
	# than the 2 seconds), so this death's own wait is held until they are ready
	# and what must fit into the 2 seconds is checked as an amount of work.
	world.hp=1
	var experience_before: int=world.experience
	service.popup_delay_override=600.0
	WindowPrewarm.last_run={}
	# As on the phone: the session's first death, with little memory free.
	popup_script.set("_opened",false)
	popup_script.set("_scope_pack",null)
	MEMORY_PRESSURE.observe(MEMORY_PRESSURE.LOW_KB-1)
	world._on_player_poison_tick(2)
	check(popup_script.get("_scope_pack")==null,"the frame of the death does not read and check the popup's pack itself")
	check(service.blocked() and service.pending.is_empty(),"lethal tick saves the death")
	check(not controller.death_popup_is_open() and not is_instance_valid(service.death_overlay),"nothing pops up at the moment of death")
	await watch_preparation(controller)
	# The same saved death shown again, now with the original delay.
	service.popup_delay_override=-1.0
	MEMORY_PRESSURE.reset()
	var pack: RefCounted=DeathPopup.pack()
	var cache: RefCounted=pack._texture_cache
	var opening: Dictionary={"before":cache._cost.keys(),"made":null}
	var sample: Callable=func() -> void:
		if opening.made!=null:return
		var held: Array=cache._cost.keys()
		if controller.death_popup_is_open():opening.made=held.filter(func(key: String) -> bool:return not opening.before.has(key))
		else:opening.before=held
	process_frame.connect(sample)
	service.show_death()
	await opens_after_original_delay(controller,"PvE")
	process_frame.disconnect(sample)
	if not check(controller.death_popup_is_open(),"original popup opens after the 2 second delay (%s)" % str(world.hud.original_main_ui_status.get("death_popup",{}))):await finish(world);return
	check(not is_instance_valid(service.death_overlay),"no TWILIGHT overlay over a saved death")
	# The preparation reads the pictures the scenes name. A particle names its own
	# picture in its file: this popup has one (128x128), made when it opens.
	var named: Dictionary={}
	for member: String in DeathPopup.REQUIRED:WindowPrewarm._collect(pack.scene(member),named)
	var made: Array=opening.made if opening.made!=null else []
	var late: Array=made.filter(func(key: String) -> bool:return named.has(key.trim_suffix(":true")))
	evidence["made by the opening frame"]=made
	check(named.size()>50 and opening.made!=null and late.is_empty(),"the frame that opens the popup makes none of the %d pictures of its scenes: %s" % [named.size(),late])
	check(made.size()<=1,"and no more than the picture of its particle: %s" % [made])
	check(pack!=null and is_same(pack._fonts,controller._pack._fonts),"the popup writes with the main pack's fonts, not a second copy of the same files")
	var popup: RefCounted=controller.death_popup()
	var m: Dictionary=popup.last_result.model
	var entry: Dictionary=service.state.records[-1]
	evidence["pve"]={"model":m.duplicate(),"picture":popup.last_result.picture}
	(evidence.pve.model as Dictionary).erase("item")
	check(popup.scene().source_member==DeathPopup.ROOT,"scene is DeathPenalty_Popup_Recovery")
	check(int(m.exp_lost)==int(entry.exp) and int(entry.exp)>0 and world.experience==experience_before-int(entry.exp),"experience row is the recorded loss")
	check(text_of(popup,"Desc/Text_Before/Text_Result")==DeathPopup._loss_text(int(entry.exp),world.exp_need),"Text_Before shows -N (x.x%%) of the recorded loss: %s" % text_of(popup,"Desc/Text_Before/Text_Result"))
	check(not shown(popup,"Desc/Text_After") and not shown(popup,"Desc/Txt_Defrnse") and not shown(popup,"Desc/Txt_Loss"),"no reduction: no after value, 손실 방어 or 추가 손실")
	check(entry.get("item",{}).is_empty() and node_of(popup,"DP_Slot01")==null,"no item is lost: the popup shows no item slot")
	check(int(world.inventory.get(kept_name,0))==1 and str(world.item_instances.get("910001",{}).get("name",""))==kept_name,"%s stays in the bag at a forced 100%% loss" % kept_name)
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
	# --- B: PvP death by an AI user whose 죽음 raises the loss.
	world.player.global_position=danger
	world.hp=1
	service.pvp_killer="테스트유저";service.pvp_killer_clan="테스트혈맹";service.pvp_killer_death=9
	world._on_player_poison_tick(2)
	service.pvp_killer="";service.pvp_killer_clan="";service.pvp_killer_death=0
	# A real death, its own original delay from start to end.
	await opens_after_original_delay(controller,"PvP")
	service.popup_delay_override=0.0
	entry=service.state.records[-1]
	check(bool(entry.get("pvp",false)) and str(entry.get("pvp_killer_clan",""))=="테스트혈맹","PvP record keeps the killer and clan")
	if check(controller.death_popup_is_open(),"PvP death opens the popup"):
		popup=controller.death_popup();m=popup.last_result.model
		check(shown(popup,"Restart/Opponent") and text_of(popup,"Opponent/Text_Name")=="테스트유저" and text_of(popup,"Opponent/Text_ClanName")=="테스트혈맹","공격한 대상 shows the AI user and clan")
		check(node_of(popup,"DP_Slot01")==null,"PvP: experience only, no item slot")
		if check(is_equal_approx(float(entry.death_stat_policy.get("exp_extra",0.0)),0.9),"the killer's 죽음 9 adds 0.9 percentage points"):
			check(int(entry.get("exp_base",-1))>0 and int(entry.exp_base)<int(entry.exp),"record keeps the loss before the addition")
			check(shown(popup,"Desc/Text_After") and text_of(popup,"Desc/Text_After/Text_Result")==DeathPopup._loss_text(int(entry.exp),world.exp_need) and text_of(popup,"Desc/Text_Before/Text_Result")==DeathPopup._loss_text(int(entry.exp_base),world.exp_need),"before/after values of the raised loss")
			check(shown(popup,"Desc/Txt_Loss") and text_of(popup,"Desc/Txt_Loss")==DeathPopup.TEXT_LOSS % 0.9 and popup.last_result.model.reduced==false,"추가 손실 shows the addition")
			check(popup.last_result.clip=="Fx_Loss","Fx_Loss plays for the raised loss")
		var started: int=Time.get_ticks_usec()
		controller.try_open_death_popup(service)
		evidence["reopen_ms"]=(Time.get_ticks_usec()-started)/1000.0
		popup=controller.death_popup()
		evidence["pvp"]={"exp":entry.exp,"exp_base":entry.get("exp_base",null),"extra":m.extra,"clip":popup.last_result.clip}
		await tap(button_center(popup,"Btn_Restart_Center"))
		check(not service.blocked() and not controller.death_popup_is_open(),"PvP popup 재시작 revives")
	await killer_message_is_prepared(world,controller,danger)
	await revived_before_the_popup(world,controller,danger)
	await late_scope_read(world,controller,danger)
	service.popup_delay_override=0.0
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
	# --- D: the popup's files turn out unusable while the worker reads them.
	controller.close_death_popup()
	service.popup_delay_override=600.0
	popup_script.set("_opened",false)
	popup_script.set("_scope_pack",null)
	service.show_death()
	while popup_script.call("reading"):OS.delay_msec(5)
	popup_script.set("_read",{"scope":{}})
	await frames(3)
	check(is_instance_valid(service.death_overlay) and not controller.death_popup_is_open(),"unusable popup files show the overlay without waiting for the delay")
	# --- E: the world goes after the preparation and before the popup.
	service.resurrect()
	popup_script.set("_opened",false)
	popup_script.set("_scope_pack",null)
	die(world,danger)
	await frames(3)
	while DeathPopup.reading():await process_frame
	await frames(3)
	await preparation_ends()
	var last_pack: RefCounted=DeathPopup.pack()
	var last_refs: Dictionary=pictures_of(last_pack,DeathPopup.REQUIRED)
	check(held(last_pack,last_refs).size()>50,"prepared for a popup that does not come: %d" % held(last_pack,last_refs).size())
	world.queue_free()
	await frames(3)
	check(held(last_pack,last_refs).is_empty(),"a world that goes leaves none of its pictures: %d" % held(last_pack,last_refs).size())
	await finish(null)

func die(world: Node, danger: Vector2) -> void:
	world.player.global_position=danger
	world.hp=1
	world._on_player_poison_tick(2)
	check(world.death_recovery.blocked() and world.death_recovery.pending.is_empty(),"a saved death")

func pictures_of(pack: RefCounted, members: Array[String]) -> Dictionary:
	var refs: Dictionary={}
	for member: String in members:WindowPrewarm._collect(pack.scene(member),refs)
	return refs

func held(pack: RefCounted, refs: Dictionary) -> Array:
	return refs.keys().filter(func(key: String) -> bool:return pack._texture_cache._resident.has(key+":true"))

## The preparation is over: no run starts again for some frames.
func preparation_ends() -> void:
	var still: int=0
	var until: int=Time.get_ticks_msec()+60000
	while still<4 and Time.get_ticks_msec()<until:
		still=0 if WindowPrewarm.running() else still+1
		await process_frame

## An AI user's kill shows his message effect, from the main pack: its pictures
## too are there before the popup opens.
func killer_message_is_prepared(world: Node, controller: Variant, danger: Vector2) -> void:
	var service=world.death_recovery
	var users: Object=world.ai_users
	if users.state.state.roster.is_empty():
		var rng:=RandomNumberGenerator.new()
		rng.seed=5
		users.state.create_member(60,rng)
	var killer: String=str(users.state.state.roster.values()[0].name)
	var said: Dictionary=users.messages.killer_message(killer)
	if not check(not said.is_empty(),"an AI user with a message"):return
	var main: RefCounted=controller._pack
	var refs: Dictionary=pictures_of(main,[DeathPopup._effect_member(said)] as Array[String])
	main.trim_texture_cache(0)
	check(not refs.is_empty() and held(main,refs).is_empty(),"his effect %s is not loaded yet" % DeathPopup._effect_member(said))
	service.popup_delay_override=600.0
	service.pvp_killer=killer
	die(world,danger)
	service.pvp_killer=""
	await preparation_ends()
	var ready: Array=held(main,refs)
	evidence["killer effect"]=[DeathPopup._effect_member(said),refs.size(),ready.size()]
	check(ready.size()==refs.size(),"the %d pictures of the killer's effect are ready before the popup opens: %d" % [refs.size(),ready.size()])
	check(not controller.death_popup_is_open(),"and the popup still waits")
	service.popup_delay_override=0.0
	var before: Dictionary=main._texture_cache.metrics()
	service.show_death()
	check(controller.death_popup_is_open() and controller.death_popup().last_result.message.effect,"the popup shows the effect")
	evidence["killer misses"]=int(main._texture_cache.metrics().misses)-int(before.misses)
	check(service.resurrect().get("ok",false),"revived from the killer's popup")

## The popup never comes: nothing is prepared for it, and what a running
## preparation had read is given back.
func revived_before_the_popup(world: Node, controller: Variant, danger: Vector2) -> void:
	var service=world.death_recovery
	var maintenance: Object=world.inventory_automation.maintenance
	var pack: RefCounted=DeathPopup.pack()
	var refs: Dictionary=pictures_of(pack,DeathPopup.REQUIRED)
	service.popup_delay_override=600.0
	MEMORY_PRESSURE.observe(MEMORY_PRESSURE.LOW_KB-1)
	# An AUTO schedule with 사망 시 스케줄 유지 and a free restore left.
	var kept: Dictionary=maintenance.schedule_settings()
	check(maintenance.schedule_save(kept.merged({"enabled":true,"phase":"idle","keep_on_death":true},true)),"an AUTO schedule that goes on after a death")
	pack._texture_cache.clear(true)
	WindowPrewarm.last_run={}
	world.player.auto_enabled=true
	die(world,danger)
	check(maintenance.schedule_settings().phase=="dead","the schedule takes the death: %s" % [maintenance.schedule_settings()])
	await frames(20)
	check(WindowPrewarm.last_run.is_empty() and held(pack,refs).is_empty(),"nothing is prepared for a popup the schedule's revival comes before: %s" % [WindowPrewarm.last_run])
	maintenance.next_schedule_step_ms=0
	maintenance._schedule_tick()
	check(not service.blocked() and world.hp>0,"the schedule revives")
	check(maintenance.schedule_save(kept),"the schedule is off again")
	world.player.auto_enabled=false
	await preparation_ends()
	# Its revival fails: the popup comes, so it is prepared after all.
	check(maintenance.schedule_save(kept.merged({"enabled":true,"phase":"idle","keep_on_death":true},true)),"the schedule once more")
	pack._texture_cache.clear(true)
	WindowPrewarm.last_run={}
	world.player.auto_enabled=true
	die(world,danger)
	world.player.auto_enabled=false
	await frames(5)
	check(maintenance.schedule_save(kept),"the schedule gives up")
	await frames(3)
	await preparation_ends()
	check(WindowPrewarm.last_run.get("stopped")=="done" and held(pack,refs).size()>50,"a death the schedule gives up is prepared: %s" % [WindowPrewarm.last_run])
	check(service.resurrect().get("ok",false) and held(pack,refs).is_empty(),"revived without its popup, the finished pictures go: %d" % held(pack,refs).size())
	# Revived in the middle of the preparation.
	WindowPrewarm.last_run={}
	die(world,danger)
	var until: int=Time.get_ticks_msec()+30000
	while int(WindowPrewarm.last_run.get("textures",0))==0 and Time.get_ticks_msec()<until:await process_frame
	var run: Dictionary=WindowPrewarm.last_run
	check(WindowPrewarm.running() and not held(pack,refs).is_empty(),"the preparation is under way: %s" % [run])
	check(service.resurrect().get("ok",false),"revived meanwhile")
	await preparation_ends()
	evidence["stopped"]=run
	check(not WindowPrewarm.running() and run.stopped=="unwanted" and int(run.textures)<50,"the preparation ends with the death: %s" % [run])
	check(held(pack,refs).is_empty(),"and gives back what it had read: %d" % held(pack,refs).size())
	MEMORY_PRESSURE.reset()

## The popup's files are still being read when its delay ends (a phone that
## never hashed them): the pictures get a bounded time before it opens.
func late_scope_read(world: Node, controller: Variant, danger: Vector2) -> void:
	var service=world.death_recovery
	for held_up: bool in [false,true]:
		var delay: float=0.5 if held_up else 6.0
		service.popup_delay_override=delay
		popup_script.set("_opened",false)
		popup_script.set("_scope_pack",null)
		var into: Dictionary={}
		popup_script.set("_read",into)
		popup_script.set("_read_task",WorkerThreadPool.add_task(func() -> void:
			OS.delay_msec(int(delay*1000.0)+500)
			DeathPopup._read_scope(into)))
		WindowPrewarm.last_run={}
		die(world,danger)
		var started: int=Time.get_ticks_msec()
		var early: bool=false
		while DeathPopup.reading() and Time.get_ticks_msec()-started<60000:
			await process_frame
			early=early or controller.death_popup_is_open()
		var read: int=Time.get_ticks_msec()
		check(not early and read-started>int(delay*1000.0),"no popup while its files are read")
		while not controller.death_popup_is_open() and Time.get_ticks_msec()-read<60000:
			# A preparation that never ends.
			if held_up:popup_script.set("_preparing",true)
			await process_frame
		var waited: int=Time.get_ticks_msec()-read
		evidence["late read, held up" if held_up else "late read"]={"waited_ms":waited,"run":WindowPrewarm.last_run}
		if held_up:check(controller.death_popup_is_open() and waited>=200 and waited<5000,"a preparation that does not end holds the popup for a bounded time: %d ms" % waited)
		else:check(controller.death_popup_is_open() and WindowPrewarm.last_run.get("stopped")=="done","after a late read the popup opens with its pictures prepared: %s" % [WindowPrewarm.last_run])
		popup_script.set("_preparing",false)
		check(service.resurrect().get("ok",false),"revived after the late popup")

func opens_after_original_delay(controller: Variant, label: String) -> void:
	await create_timer(1.2).timeout
	check(not controller.death_popup_is_open(),label+": still hidden before 2 seconds")
	await create_timer(1.2).timeout
	await frames()

## Follows the preparation frame by frame. The run counts every frame it gives
## back, so a run that advances by one in every frame never pauses.
func watch_preparation(controller: Variant) -> void:
	# The first death's pack is read by a worker before its pictures.
	var begun: int=Time.get_ticks_msec()
	while WindowPrewarm.last_run.is_empty() and Time.get_ticks_msec()-begun<30000:await process_frame
	check(WindowPrewarm.running() and not WindowPrewarm.last_run.is_empty(),"the preparation starts with the wait, little free memory or not")
	var paused: int=0
	var most: int=0
	var early: bool=false
	var until: int=Time.get_ticks_msec()+60000
	while WindowPrewarm.running() and Time.get_ticks_msec()<until:
		var run: Dictionary=WindowPrewarm.last_run
		var before: Array=[int(run.get("frames",0)),int(run.get("textures",0))]
		await process_frame
		if not WindowPrewarm.running():break
		if int(run.get("frames",0))!=before[0]+1:paused+=1
		most=maxi(most,int(run.get("textures",0))-int(before[1]))
		early=early or controller.death_popup_is_open()
	var made: Dictionary=WindowPrewarm.last_run
	evidence["prepared"]=made.merged({"paused":paused,"most_in_a_frame":most})
	check(made.get("members")==DeathPopup.REQUIRED.size() and made.get("stopped")=="done" and int(made.get("textures",0))>50,"the popup's pictures are prepared during the delay: %s" % str(made))
	check(paused==0 and int(made.get("frames",0))>0,"the preparation goes on in every frame (%d paused)" % paused)
	check(not early,"the popup waits for its delay, not for the pictures")
	check(int(made.get("textures",0))<=MOST_PICTURES and int(made.get("pages",0))<=MOST_PAGES and int(made.get("bytes",0))<=MOST_BYTES,"no more work than the 2 seconds were measured with: %s" % str(made))

func finish(world: Variant) -> void:
	if is_instance_valid(world):world.queue_free()
	await process_frame
	FRESH.restore(aside)
	var result: Dictionary=PRESENCE.partial({"checks":checks,"failures":failures,"evidence":evidence},pack_ran,"original death popup on actual Main")
	print("SOURCE_DEATH_POPUP_RESULT ",JSON.stringify(result))
	quit(0 if failures.is_empty() else 1)
