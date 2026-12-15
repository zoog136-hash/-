extends SceneTree
const QA=preload("res://tests/qa_class_selection.gd")
const POSITIONS=preload("res://tests/active_source_test_positions.gd")
var failures: Array[String]=[]
var checks: int=0
var world
var rt
var travel
var evidence: String=""
var diagnostics: Dictionary={}
func _initialize() -> void:call_deferred("run")
func check(ok: bool, message: String) -> void:
	checks+=1
	if not ok:failures.append(message);print("SYMBOL_TRAVEL_FAIL "+message)
func finish(extra: Dictionary={}) -> void:
	var result: Dictionary={"checks":checks,"failures":failures,"display":DisplayServer.get_name(),"diagnostics":diagnostics}
	result.merge(extra,true)
	print("SYMBOL_TRAVEL_RESULT ",JSON.stringify(result))
	if is_instance_valid(world):world.queue_free()
	await process_frame
	quit(0 if failures.is_empty() else 1)
func frames() -> void:
	for i: int in range(3):await process_frame
func tap(control: Control, point: Vector2=Vector2.INF) -> void:
	if control==null:check(false,"missing native control");return
	if point==Vector2.INF:point=control.size/2
	for down: bool in [true,false]:
		var event=InputEventScreenTouch.new();event.index=84;event.pressed=down;event.position=control.get_global_transform_with_canvas()*point;root.push_input(event,true)
	await frames()
func screen():return world.hud.workspace.find_child("SymbolTravelView",true,false)
## With the installed 523 UI pack the game opens its 기억 장소 choice in the
## original 나의 기억장소 window (source_main_memory_window); without it, in
## the TWILIGHT SymbolTravelView. Each path is required where it applies.
func pack_memory() -> bool:
	var ui: Variant=world.hud.original_main_ui_controller
	return is_instance_valid(ui) and ui.feature_window_available("memory_places")
func memory_window() -> RefCounted:
	var ui: Variant=world.hud.original_main_ui_controller
	return ui.feature_window("memory_places") if is_instance_valid(ui) and ui.feature_window_is_open("memory_places") else null
func picker_open() -> bool:return memory_window()!=null if pack_memory() else screen()!=null
func accept_confirmation() -> void:
	var dialog: Node=world.hud.get_node_or_null("Root/TwilightConfirmation")
	check(dialog!=null and not dialog.is_queued_for_deletion(),"HUD confirmation opened")
	if dialog!=null:dialog._accept()
	await frames()
func capture(label: String) -> void:
	if evidence.is_empty() or DisplayServer.get_name()=="headless":return
	await frames();await RenderingServer.frame_post_draw
	check(root.get_texture().get_image().save_png(evidence.path_join(label+".png"))==OK,"viewport capture "+label)
func run() -> void:
	var source_required: bool=not POSITIONS.SOURCE.not_installed()
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--evidence="):evidence=arg.trim_prefix("--evidence=")
		if arg.begins_with("--source523-pack="):source_required=true
	if not evidence.is_empty():DirAccess.make_dir_recursive_absolute(evidence)
	root.size=Vector2i(1280,720)
	world=load("res://Main.tscn").instantiate();root.add_child(world)
	check(QA.enter_game(world,"마법사"),"actual wizard class confirmation")
	if source_required:await QA.wait_for_aden_source(self,world)
	diagnostics["source_required"]=source_required
	diagnostics["initial_state"]=POSITIONS.casting_state(world)
	if world.field_map == null:
		# Remembered locations need a walkable map: only the installed 523 pack
		# provides one (pre-November maps were removed).
		if source_required:
			check(false,"original definitions/pack supplied but bookmark field is unavailable: "+str(diagnostics.initial_state))
		else:print("SYMBOL_TRAVEL_NOT_RUN: no map without the installed 523 pack")
		await finish({"map":"missing_source_map" if source_required else "not_installed"})
		return
	world.set_process(false);world.field_population.set_process(false);world.player.set_physics_process(false);world.player.set_auto_enabled(false)
	for mob: TwilightMonster in world.monsters_root.get_children():mob.set_physics_process(false)
	rt=world.growth;travel=rt.travel
	# The ordinary current 523 순간이동 주문서 (각인) (ItemClass 313, the
	# starter kit's random-teleport scroll). A bare legacy "순간이동 주문서"
	# stack is replaced on load (legacy_item_migration523, 2026-11-13).
	world._grant_playtest_catalog_variant("m523:item:313",3)
	var scroll: String=""
	for key: Variant in world.inventory:
		if str(key).ends_with("원본#313"):scroll=str(key)
	# The starter kit may already hold this stack; counts below are relative.
	var base: int=int(world.inventory.get(scroll,0))
	check(not scroll.is_empty() and base>=3,"actual 523 teleport scroll granted")
	rt.restore(rt.empty_state());check(not travel.enabled(),"no native control without ownership")
	travel.open();await frames();screen().label_input.text="처음 위치"
	if DisplayServer.get_name()!="headless":await tap(screen().find_child("SymbolRemember",true,false))
	else:screen().show_result(travel.remember("처음 위치",int(rt.state.revision)))
	check(screen().result.text.contains("기억했습니다"),"native registration remembers real traversable field location")
	check(travel.marks().size()==1,"first mark committed")
	var origin: Vector2=world.player.global_position
	var request: Dictionary={"kind":"scroll","name":scroll}
	check(not travel.quote(0,request,world.active_map_id,int(rt.state.revision)).ok,"locked symbol cannot use saved destination")
	var fixture: Dictionary=rt.state.duplicate(true)
	fixture.emblems["eva"]={"stage":30,"attempts":10,"spent":0,"guaranteed":false,"absolute":0,"absolute_grades":[1,2]}
	rt.restore(fixture);world.inventory["축복의 열쇠"]=1000
	for grade: int in [3,4,5]:
		var unlocked: Dictionary=rt.execute("absolute","eva",grade,int(rt.state.revision))
		check(unlocked.ok,"Eva reachable tier "+str(grade)+" · "+str(unlocked.message))
	if not travel.enabled():
		print("SYMBOL_TRAVEL_SETUP ",rt.validate(rt.state)," ",world.source_save_blocked," ",world.player.global_position)
		world.queue_free();await process_frame;quit(1);return
	check(travel.enabled() and rt.bonus("potion_flat:flat")==30 and rt.bonus("potion_percent:percent")==30,"full Eva source rewards now reachable")
	var destination: Vector2=world.field_map.random_landing(world.rng,origin)
	check(destination.is_finite() and world.field_map.point_clear(destination,4),"real current source-map second location")
	world.player.global_position=destination
	check(travel.remember("다음 위치",int(rt.state.revision)).ok,"remember second source-map point")
	# 이름 변경 (audit 2026-12-10 A14): validated save, same name rule.
	var renamed: Dictionary=travel.rename(1,"  사냥터 입구  ",int(rt.state.revision))
	check(renamed.ok and str(travel.marks()[1].name)=="사냥터 입구" and travel.marks().size()==2,"rename stores the trimmed name of the selected mark: "+str(renamed))
	check(not travel.rename(1,"   ",int(rt.state.revision)).ok and not travel.rename(5,"x",int(rt.state.revision)).ok and not travel.rename(1,"x",int(rt.state.revision)-1).ok,"rename refuses an empty name, a missing mark and a stale revision")
	var revision: int=int(rt.state.revision)
	check(not travel.quote(0,request,"other_map",revision).ok,"stale origin map rejected")
	check(not travel.quote(0,request,world.active_map_id,revision-1).ok,"stale revision rejected")
	var valid: Dictionary=rt.state.duplicate(true)
	rt.state.teleport_bookmarks[0].layout_key="stale"
	check(not travel.quote(0,request,world.active_map_id,revision).ok,"changed terrain revision rejected")
	rt.restore(valid);revision=int(rt.state.revision)
	rt.state.teleport_bookmarks[0].map_id="another_map"
	check(not travel.quote(0,request,world.active_map_id,revision).ok,"cross-map admission not bypassed")
	rt.restore(valid)
	rt.state.teleport_bookmarks[0].position=[100000000,100000000]
	check(not travel.quote(0,request,world.active_map_id,revision).ok,"blocked or out-of-field remembered coordinate rejected")
	rt.restore(valid)
	world.player.apply_stun(1)
	check(not travel.quote(0,request,world.active_map_id,revision).ok,"stun rechecked at confirmation")
	world.player.clear_status_effects()
	check(world._save_game(true)==OK,"baseline real atomic save")
	var sha: String=FileAccess.get_sha256(world.save_path())
	var before: Dictionary=rt.state.duplicate(true);var inv: Dictionary=world.inventory.duplicate(true);var ids: Dictionary=world.item_instances.duplicate(true)
	world.equipment_collections.test_save_writer=func(_p: String,_d: Dictionary) -> Error:return ERR_CANT_CREATE
	check(not travel.travel(0,request,world.active_map_id,revision).ok,"failed scroll save rejected")
	check(world.player.global_position==destination and world.inventory==inv and rt.state==before and world.item_instances==ids and FileAccess.get_sha256(world.save_path())==sha,"failed move preserves position, scrolls, physical IDs, growth and file bytes")
	check(not travel.remember("저장 실패",revision).ok and travel.marks().size()==2,"failed bookmark write leaves list intact")
	check(not travel.rename(0,"새 이름",revision).ok and str(travel.marks()[0].name)!="새 이름","failed rename write keeps the old name")
	world.equipment_collections.test_save_writer=Callable()
	# An original 523 use whose save failed blocks further original uses
	# until the save is loaded again (patch523_owner_state_problem), as the
	# game tells the player; reload it as the player would.
	if not str(world.patch523_owner_state_problem).is_empty():
		world._load_game(true);world.set_process(false);world.field_population.set_process(false);world.player.set_physics_process(false)
		print("SYMBOL_TRAVEL_RELOAD ",JSON.stringify({"problem":str(world.patch523_owner_state_problem),"position":[world.player.global_position.x,world.player.global_position.y],"destination":[destination.x,destination.y],"scrolls":world.inventory.get(scroll,0),"base":base,"marks":travel.marks().size()}))
		check(str(world.patch523_owner_state_problem).is_empty(),"reloading after the failed original save restores original use")
		check(int(world.inventory.get(scroll,0))==base and travel.marks().size()==2,"the reload keeps the scrolls and remembered marks")
	world.active_skill_buffs["Travel retained"]={"remaining":20.0,"speed":1.1}
	world._use_quick_item(scroll);await frames()
	check(picker_open() and world.inventory[scroll]==base and world.player.global_position==destination,"real quick-item opens picker before any cost or movement")
	if pack_memory() and memory_window()!=null:
		var memory: RefCounted=memory_window()
		memory._select(0)
		check(memory.selected==0 and world.inventory[scroll]==base,"selecting a valid remembered location stages it without cost")
		await capture("symbol523-remembered-choice-1280x720")
		check(str(memory._select(0).get("quoted",""))=="travel" and world.inventory[scroll]==base,"tapping the selected location quotes the move before any cost")
		var dialog: Node=world.hud.get_node_or_null("Root/TwilightConfirmation")
		check(dialog!=null and not dialog.is_queued_for_deletion(),"HUD confirmation opened")
		if dialog!=null:
			dialog._accept()
			if is_instance_valid(dialog):dialog._accept() # a repeated press in the same frame
		await frames()
		check(world.player.global_position.is_equal_approx(origin) and world.inventory[scroll]==base-1,"native confirmation moves to exact remembered point and spends one scroll")
		check(world.active_skill_buffs.has("Travel retained"),"travel does not clear unrelated skill buffs")
		check(memory_window()==null,"successful move closes the window and repeat confirmation cannot spend")
	else:
		if DisplayServer.get_name()!="headless":
			await tap(screen().listing,screen().listing.get_item_rect(0).get_center())
		else:screen().select(0)
		check(not screen().confirm.disabled,"selected valid remembered location enables confirmation")
		await capture("symbol523-remembered-choice-1280x720")
		if DisplayServer.get_name()!="headless":await tap(screen().confirm)
		else:screen().commit()
		check(world.player.global_position.is_equal_approx(origin) and world.inventory[scroll]==base-1,"native confirmation moves to exact remembered point and spends one scroll")
		check(world.active_skill_buffs.has("Travel retained"),"travel does not clear unrelated skill buffs")
		check(screen().result.text.contains("순간이동했습니다") and screen().confirm.disabled,"result visible and repeat click cannot spend")
	await capture("symbol523-remembered-result-1280x720")
	var state: Dictionary=rt.state.duplicate(true)
	world._load_game(true);world.set_process(false);world.field_population.set_process(false);world.player.set_physics_process(false)
	check(travel.marks().size()==2 and world.player.global_position.is_equal_approx(origin) and world.inventory[scroll]==base-1,"real save/reload preserves marks, destination and exact consumption")
	check(rt.state.get("teleport_bookmarks",[])==state.teleport_bookmarks,"bookmark fields survive JSON round trip")
	# The scroll may return to the starting village. The following spell
	# phase needs actual casting ground, after the scroll round trip is checked.
	var ground: Dictionary=await POSITIONS.prepare_casting(world)
	diagnostics["spell_ground"]=ground
	check(bool(ground.get("ok",false)),"remembered spell casting ground ready: "+str(ground))
	if not ground.get("ok",false):
		await finish();return
	var record: Dictionary=world.original_skills.catalog.record_for("텔레포트")
	# Restore the isolated buff fixture after the normal loader prunes unknown skills.
	world.active_skill_buffs["Travel retained"]={"remaining":20.0,"speed":1.1}
	world.mp=world._effective_max_mp();world.hp=world._effective_max_hp();world.skill_cooldowns.clear();world.skill_global_cooldown=0
	world.hud.message_label.text=""
	var ready: bool=not record.is_empty() and world.original_skills.ready(record,true)
	diagnostics["spell_ready"]={"ready":ready,"id":record.get("id",""),"owned":world.original_skills.catalog.owned(record) if not record.is_empty() else false,"enabled":world.original_skills.catalog.enabled(record) if not record.is_empty() else false,"state":POSITIONS.casting_state(world),"mp":world.mp,"cooldowns":world.skill_cooldowns.duplicate(true),"global_cooldown":world.skill_global_cooldown}
	check(ready,"real learned common teleport is ready")
	if record.is_empty():
		await finish();return
	var resolved: Dictionary=world.original_skills.catalog.resolve(record)
	diagnostics.spell_ready["cost_reason"]=world.original_skills.cost_reason(resolved)
	var spell: Dictionary={"kind":"original","id":str(record.id)}
	var mana_before: int=world.mp
	world.mp=0
	var no_mana: Dictionary=travel.quote(1,spell,world.active_map_id,int(rt.state.revision))
	diagnostics["no_mana_quote"]=no_mana
	check(not no_mana.ok,"selected spell still requires mana")
	world.mp=mana_before
	diagnostics["spell_quote"]=travel.quote(1,spell,world.active_map_id,int(rt.state.revision))
	var choice_cooldowns: Dictionary=world.skill_cooldowns.duplicate(true)
	var choice_global: float=world.skill_global_cooldown
	world.hud.message_label.text=""
	var cast: bool=world.original_skills.cast(record)
	diagnostics["spell_choice"]={"cast":cast,"picker_open":picker_open(),"mp_before":mana_before,"mp_after":world.mp,"cooldowns":world.skill_cooldowns.duplicate(true),"state":POSITIONS.casting_state(world)}
	check(not cast and picker_open() and world.mp==mana_before and world.skill_cooldowns==choice_cooldowns and world.skill_global_cooldown==choice_global,"real spell opens choice without early MP or cooldown")
	check(world._save_game(true)==OK,"pre-spell save")
	sha=FileAccess.get_sha256(world.save_path());before=rt.state.duplicate(true);inv=world.inventory.duplicate(true)
	var cd: Dictionary=world.skill_cooldowns.duplicate(true)
	world.active_skill_buffs["Travel stealth"]={"remaining":20.0,"stealth":true}
	var buffs: Dictionary=world.active_skill_buffs.duplicate(true)
	var injected: Dictionary={"calls":0}
	world.equipment_collections.test_save_writer=func(_p: String,_d: Dictionary) -> Error:
		injected.calls+=1
		return ERR_CANT_CREATE
	var failed_spell: Dictionary=travel.travel(1,spell,world.active_map_id,int(rt.state.revision))
	diagnostics["failed_spell"]={"result":failed_spell,"writer_calls":injected.calls,"state":POSITIONS.casting_state(world)}
	check(not failed_spell.ok and int(injected.calls)>0,"spell failed write rejected")
	check(world.mp==mana_before and world.skill_cooldowns==cd and world.inventory==inv and rt.state==before and world.active_skill_buffs==buffs and FileAccess.get_sha256(world.save_path())==sha,"failed spell write preserves MP, cooldown, items, buffs, growth and file")
	world.equipment_collections.test_save_writer=Callable()
	var committed: Dictionary=travel.travel(1,spell,world.active_map_id,int(rt.state.revision))
	diagnostics["committed_spell"]={"result":committed,"state":POSITIONS.casting_state(world),"mp":world.mp,"cooldowns":world.skill_cooldowns.duplicate(true)}
	check(committed.ok,"actual spell travel commits")
	check(world.player.global_position.is_equal_approx(destination) and world.mp==mana_before-int(resolved.get("mp",0)),"selected spell preserves existing mana cost and destination")
	check(float(world.skill_cooldowns.get(str(resolved.name),-1))>=0,"selected spell retains cooldown consumer")
	check(world.inventory[scroll]==base-1,"spell does not consume a scroll")
	var saved_spell: Dictionary=JSON.parse_string(FileAccess.get_file_as_string(world.save_path()))
	check(not world.active_skill_buffs.has("Travel stealth") and not saved_spell.active_skill_buffs.has("Travel stealth") and world.active_skill_buffs.has("Travel retained"),"spell reveals stealth in live and saved state while retaining unrelated buffs")
	check(not travel.quote(0,spell,world.active_map_id,int(rt.state.revision)).ok,"spell cooldown prevents immediate reuse")
	var invalid: Dictionary=rt.state.duplicate(true);invalid.teleport_bookmarks[0].position=["invalid",1]
	check(not rt.validate(invalid).is_empty(),"malformed bookmark save rejected")
	invalid=rt.state.duplicate(true);invalid.teleport_bookmarks=[]
	for i: int in range(int(travel.POLICY.bookmark_limit)+1):invalid.teleport_bookmarks.append(travel.marks()[0])
	check(not rt.validate(invalid).is_empty(),"configured bookmark capacity enforced at load")
	if pack_memory():
		travel.open();await frames()
		var memory: RefCounted=memory_window()
		check(memory!=null,"original memory window opens for deletion")
		if memory!=null:
			memory._select(0)
			check(str(memory._forget().get("quoted",""))=="forget" and travel.marks().size()==2,"original delete asks before removing")
			await accept_confirmation()
		check(travel.marks().size()==1,"native delete commits exact selected mark")
		if DisplayServer.get_name()!="headless":
			world._use_quick_item(scroll);await frames();root.size=Vector2i(854,480);await frames()
			await capture("symbol523-remembered-854x480")
			memory=memory_window()
			check(memory!=null,"original memory window reopens from the scroll")
			if memory!=null:memory._close_requested()
			await frames()
			check(memory_window()==null and world.inventory[scroll]==base-1,"native cancellation spends nothing")
	else:
		screen().refresh();screen().select(0);await frames()
		if DisplayServer.get_name()!="headless":await tap(screen().find_child("SymbolForget",true,false))
		else:screen().show_result(travel.forget(0,int(rt.state.revision)))
		check(travel.marks().size()==1,"native delete commits exact selected mark · "+screen().result.text)
	if not pack_memory() and DisplayServer.get_name()!="headless":
		world._use_quick_item(scroll);await frames();root.size=Vector2i(854,480);await frames()
		await capture("symbol523-remembered-854x480")
		await tap(screen().find_child("SymbolTravelCancel",true,false))
		check(world.inventory[scroll]==base-1,"native cancellation spends nothing")
	await finish()
