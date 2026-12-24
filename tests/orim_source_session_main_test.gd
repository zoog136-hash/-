extends "res://tests/orim_source_entry_main_test.gd"
## Isolated Main run with the pinned 523 definitions, UI46, Giran/Orim S32/TI2
## slice and world-links. The clock and the lethal boss hit are controlled.

const OPTIONS = preload("res://scripts/maps/current523_aden_play_options.gd")
const HOST = preload("res://scripts/maps/current523_host.gd")
const START = preload("res://scripts/maps/current523_start_village.gd")
const MAP_SHA := "36775dcc2e4d22a771f226512148eda1ef7e5935127ed84c3f013f3e5ad7bad3"
const TILE_SHA := "f81e3227d72861ee899d2baf97c3295c7b717e0a8802ba1746a4a5300cbab357"

const ORIM_HELP = preload("res://scripts/ui/original_ui/source_main_help_box.gd")

func run() -> void:
	var directory: String=OS.get_environment("TWILIGHT_TEST_ORIM_TERRAIN")
	var archive: String=OS.get_environment("TWILIGHT_INVENTORY_CONTROLS_DEFINITIONS")
	if not ck(not directory.is_empty() and not archive.is_empty(),"choose the original map slice and definitions") or not ck(not FileAccess.file_exists("user://twilight_v20_save.json"),"fresh test profile"):
		quit(1)
		return
	OS.set_environment("TWILIGHT_PATCH523_CONTENT",archive)
	var options: Dictionary={"enabled":true,"navigation_profile":OPTIONS.GENERIC,
		"raw_root":directory.path_join("maps"),"tile_root":directory.path_join("tiles"),
		"source_manifest_sha256":MAP_SHA,"tile_manifest_sha256":TILE_SHA,
		"native_land_id":4,"source_position":START.source_position()}
	if not ck(OPTIONS.write(options)==OK,"only the isolated profile is configured"):
		quit(1)
		return
	HOST.refresh()
	root.size=Vector2i(896,504)
	if ck(SOURCE.identity().get("source_sha256")==SOURCE.SOURCE_SHA,"exact definitions supplied at boot"):
		w=load("res://Main.tscn").instantiate()
		root.add_child(w)
		current_scene=w
		w.set_process(false)
		w.save_timer=-100000
		ck(QA.enter_game(w),"actual Main enters")
		await frames()
		w.field_population.set_process(false)
		w.player.set_physics_process(false)
		h=w.hud
		await exact(archive)
		w.queue_free()
		await frames()
	print(result_marker()," ",JSON.stringify({"checks":checks,"failures":failures,"source_assets":"UI46_S32_TI2"}))
	quit(0 if failures.is_empty() else 1)

func result_marker() -> String:
	return "ORIM_SOURCE_SESSION_MAIN_RESULT"

func exact(_archive: String) -> void:
	await QA.wait_for_aden_source(self,w)
	if not ck(w.current523_aden_source_active() and SOURCE.identity().get("source_sha256")==SOURCE.SOURCE_SHA,"pinned original map and definitions active"): return
	w.level=85
	w.ain_service.blessing=50
	var loaded: Dictionary=w.source_dungeons.load_configured()
	if not ck(loaded.get("ok",false),"original dungeon data"): return
	ck(w.orim_current_land().get("land_id")==4,"Giran start")
	var link: Dictionary=SOURCE.row("OrimsTrailStageMessage",2902)
	var message: Dictionary=SOURCE.row("OrimsTrailMessage",int(link.get("MessageID",0)))
	var expected: String=str(SOURCE.row("DescData_Korean",int(message.get("DescID",0))).get("Description",""))
	if not ck(int(link.get("StageID",0))==2 and int(link.get("OrimsTrailCharacterID",0))==2 and "[입장]" in str(message.get("Name","")) and not expected.is_empty(),"raw Kaspa intro exists"): return
	var original_count: int=h.log_history.count(expected)
	controller=h.original_main_ui_controller
	h._open_source_dungeons("orim",0,"source_dungeons","던전")
	await frames()
	var window: RefCounted=controller.dungeon_window()
	if not ck(window!=null and window.is_open(),"original Orim window"): return
	if not await tap(dungeon_button(window,"Mission_Dungeon_TracesOrim/Btn_HelpBox"),"original Orim guide button"): return
	ck(window._help_box!=null and window._help_box.is_open() and str(window._help_box.last_result.get("member"))==ORIM_HELP.ORIM,"authored help is actually displayed")
	if window._help_box!=null: window._help_box.close()
	await frames()
	if not await tap(dungeon_button(window,"Nd_CardOff/Panel_Card/Btn_Plus"),"authored Kaspa button"): return
	if not await challenge(window): return
	if not ck(w.orim_current_land().get("land_id")==48752 and w.ain_service.blessing==40,"original paid arrival"): return
	var message_result: Dictionary=h.original_main_ui_status.get("system_message",{})
	var source_message: Node2D=controller._system_message_scene
	var visible_line: bool=h.message_label.is_visible_in_tree() and h.message_label.text==expected
	if is_instance_valid(source_message) and source_message.is_visible_in_tree():
		visible_line=message_result.get("ok",false) and message_result.get("text","")==expected
	ck(h.log_history.count(expected)==original_count+1 and visible_line,"original entry line is visible and logged once")
	var play: RefCounted=w.dungeon_play
	var run: Dictionary=play.state.active
	var start: int=int(run.started)
	w.rng.seed=2304
	play.tick(0.51,start+10)
	var wave_ids: Array[int]=[]
	for actor: Node in play.actors.values():
		actor.set_physics_process(false)
		wave_ids.append(int(actor.get_meta("declared_npc",0)))
	if not ck(wave_ids.size()==5 and wave_ids.count(79052)==5,"existing first wave uses original row #76844 and NPC #79052"): return
	var first: TwilightMonster=play.actors.values()[0]
	first.position=w.monsters_root.to_local(w.player.global_position)
	var before_hp: int=first.hp
	play.tick(0.0,start+10)
	ck(first.hp<before_hp and not play.orim_ready.is_empty(),"existing Kaspa starter auto-cast applies actual HP loss")
	play.tick(0.51,start+320)
	for actor: Node in play.actors.values(): actor.set_physics_process(false)
	var boss: TwilightMonster=play.actors.get("77344:boss")
	if not ck(is_instance_valid(boss) and int(boss.get_meta("declared_npc",0))==79142,"existing stage admits Gereng from original boss row #77344"): return
	var mark: Node = boss.name_label.get_node_or_null("SourceBossOverhead")
	ck(is_instance_valid(mark),"Gereng's original boss overhead attaches after the dungeon role is assigned")
	ck(first.name_label.get_node_or_null("SourceBossOverhead")==null,"the original ordinary Orim actor has no overhead badge")
	w.portal_cooldown=0.0
	var old_sha: String=hash_file()
	var denied: Array[int]=[0]
	w.equipment_collections.test_save_writer=func(_path: String,_data: Dictionary)->Error:
		denied[0]+=1
		return ERR_CANT_CREATE
	boss.take_damage(boss.hp+10,false,"melee")
	ck(not boss.dead,"the character's own hit does not touch an Orim actor")
	boss.take_hero_damage(boss.hp+10)
	await frames()
	var during: int=int(w.orim_current_land().get("land_id",0))
	var rejection: Dictionary={"pending":not play.pending.is_empty(),"writes":denied[0],"land":during,"saved_unchanged":hash_file()==old_sha,"ain":w.ain_service.blessing}
	print("ORIM_BOSS_REJECT ",JSON.stringify(rejection))
	ck(rejection.pending and rejection.writes==1 and during==48752 and rejection.saved_unchanged and rejection.ain==40,"failed boss settlement keeps active original field and original save")
	w.equipment_collections.test_save_writer=Callable()
	w.portal_cooldown=0.0
	play.tick(0.51,start+320)
	await frames()
	while LOADING.busy(w): await process_frame
	await frames()
	ck(play.state.active.get("status")=="cleared" and play.pending.is_empty(),"existing retry stores one clear")
	ck(w.orim_current_land().get("land_id")==4,"the accepted clear returns to Giran")
	var persisted: Dictionary=JSON.parse_string(FileAccess.get_file_as_string(w.save_path()))
	ck(play.restore(persisted.source_dungeon_play),"accepted clear decoder restores actual ledger")
	ck(h.log_history.count(expected)==original_count+1,"restore does not replay the entry line")
	var unclaimed: String=hash_file()
	var inventory: Dictionary=w.inventory.duplicate(true)
	w.equipment_collections.test_save_writer=func(_path: String,_data: Dictionary)->Error: return ERR_CANT_CREATE
	var refused: Dictionary=play.claim()
	w.equipment_collections.test_save_writer=Callable()
	ck(not refused.get("ok",true) and play.state.active.get("status","")=="cleared" and w.inventory==inventory and hash_file()==unclaimed,"refused reward save preserves the claim and live inventory")
	var claim: Dictionary=play.claim()
	var receipt: int=play.state.receipts.size()
	if not ck(claim.get("ok",false) and receipt==0 and play.state.active.is_empty() and not claim.get("granted",[]).is_empty(),"the existing main claim closes the run (no receipt) and issues supported rewards: "+str(claim.get("reason",""))): return
	var settled: Dictionary=JSON.parse_string(FileAccess.get_file_as_string(w.save_path()))
	ck(int(settled.character_source_cursor.get("native_land_id",0))==4 and settled.source_dungeon_play.active.is_empty() and settled.source_dungeon_play.receipts.is_empty(),"canonical save contains the Giran cursor and the closed run")
	w._load_game(true)
	await QA.wait_for_aden_source(self,w)
	ck(w.orim_current_land().get("land_id")==4 and not w.source_save_blocked and play.state.active.is_empty(),"Main reload accepts the saved return point and settlement")
	var claimed: String=hash_file()
	ck(not play.claim().get("ok",true) and play.state.receipts.size()==receipt and w.ain_service.blessing==40 and hash_file()==claimed,"claim cannot be repeated after reload")
	print("ORIM_BOSS_CLAIM ",JSON.stringify({"ok":claim.get("ok",false),"granted_count":claim.get("granted",[]).size(),"withheld_count":claim.get("withheld",[]).size(),"receipts":receipt}))

func challenge(window: RefCounted) -> bool:
	if not await tap(dungeon_button(window,"Nd_Challenge/Btn_Challenge"),"authored Orim challenge"): return false
	await frames()
	var dialog: Control=h.get_node("Root").get_node_or_null("TwilightConfirmation")
	if not ck(dialog!=null and dialog.get_script().resource_path.ends_with("source_main_awakening_review.gd"),"authored confirmation opens"): return false
	if not await tap(dialog.confirm_button,"authored confirmation button"): return false
	var deadline:=Time.get_ticks_msec()+68000
	while Time.get_ticks_msec()<deadline:
		await process_frame
		if get_first_node_in_group(LOADING.GROUP)==null:
			await frames()
			print("ORIM_ARRIVAL_TRANSITION ",JSON.stringify({"status":w._aden_play_controller().last_source_transition(),"problem":w._aden_play_controller().problem}))
			return true
	return ck(false,"real source load did not settle: "+str(w._aden_play_controller().problem))
