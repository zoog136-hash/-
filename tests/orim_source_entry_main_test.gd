extends "res://tests/source_inventory_controls_main_test.gd"
## Optional original UI46 plus pinned definitions. Open the actual dungeon
## screen and send touches. The arrival boundary is controlled because the
## original S32/TI2 is not part of this test. The save owner is actual Main.

const ORIM = preload("res://scripts/orim523/orim523.gd")
const LOADING = preload("res://scripts/boot/dungeon_loading.gd")

class Arrival extends RefCounted:
	const PAYMENT = preload("res://scripts/maps/current523_map_travel_payment.gd")
	var source_owned:=false
	var saving_prior_snapshot:=false
	var world: Node
	var land := 4
	var problem := "검증용 도착 거절"
	var allow := false
	var transition: Dictionary = {}
	var calls: Array[Dictionary] = []

	func current_source_land() -> Dictionary:
		return {"land_id":land,"cell":[33442,32798]}

	func enter_source_land_loading(target: int, bounds: Array, waive: Array = [], save: Dictionary = {}) -> bool:
		var overlay: Node = world.get_tree().get_first_node_in_group(LOADING.GROUP)
		var covered: bool = overlay != null and overlay.visible and overlay.first_paint_usec > 0 and (DisplayServer.get_name() == "headless" or overlay.painted)
		var result: bool = enter_source_land(target,bounds,waive,save)
		calls[-1]["covered"] = covered
		return result

	func enter_source_land(target: int, bounds: Array, _waive: Array = [], save: Dictionary = {}) -> bool:
		calls.append({"target":target,"bounds":bounds,"balance":world.ain_service.blessing,"save":save})
		transition={"ok":false,"saved":false,"uncertain":false}
		if not allow: return false
		transition=PAYMENT.commit(world,save)
		problem=str(transition.get("reason",""))
		if not transition.get("ok",false): return false
		land=target
		return true

	func last_source_transition() -> Dictionary:
		return transition

	func close(_restore: bool) -> void:
		pass

func result_marker() -> String:
	return "ORIM_ENTRY_PINNED_MAIN_RESULT"

func fallback() -> void:
	ck(false,"set the exact definition and UI paths")

func exact(archive: String) -> void:
	await QA.wait_for_aden_source(self,w)
	controller=h.original_main_ui_controller
	OS.set_environment("TWILIGHT_PATCH523_CONTENT",archive)
	SOURCE.reset()
	ORIM.release()
	w.skill_awakening=w.SKILL_AWAKENING.new()
	w.skill_awakening.configure(w)
	if not ck(is_instance_valid(controller) and SOURCE.identity().get("source_sha256")==SOURCE.SOURCE_SHA,"authored UI owner and exact definitions"): return
	var loaded: Dictionary=w.source_dungeons.load_configured()
	if not ck(loaded.get("ok",false),"dungeon projection verified: "+str(loaded.get("reason",""))): return
	var original: Dictionary=w.dungeon_play.orim_model()
	var first: Dictionary=original.get("stages",{}).get(2,{})
	if not ck(first.get("land_id")==48752 and first.get("territory",{}).get("ID")==224812,"exact ground/territory chain"): return
	var stage_messages: Array=w.source_dungeons.stage("orim",2).get("messages",[])
	var kaspa: Dictionary=SOURCE.row("OrimsTrailMessage",2782)
	var balthazar: Dictionary=SOURCE.row("OrimsTrailMessage",2882)
	var line: String=str(SOURCE.row("DescData_Korean",int(kaspa.get("DescID",0))).get("Description",""))
	var other: String=str(SOURCE.row("DescData_Korean",int(balthazar.get("DescID",0))).get("Description",""))
	ck(not line.is_empty() and not other.is_empty() and line!=other and ORIM.entry_line(stage_messages,2)==line and ORIM.entry_line(stage_messages,12)==other,"the original introduction varies by the selected hero")
	ck(ORIM.entry_line(stage_messages,0).is_empty() and ORIM.entry_line([],2).is_empty(),"a missing original entry has no substitute")
	var count: int=h.log_history.count(line)

	w.level=85
	w.ain_service.blessing=50
	var arrival:=Arrival.new()
	arrival.world=w
	w._current523_aden_play_controller=arrival
	ck(w._save_game(true)==OK,"initial disposable Main save")
	var snapshot: String=hash_file()
	var before: Dictionary=w.dungeon_play.state.duplicate(true)
	h._open_source_dungeons("orim",0,"source_dungeons","던전")
	await frames()
	var window: RefCounted=controller.dungeon_window()
	if not ck(window!=null and window.is_open() and h.original_main_ui_status["dungeon_window"].get("handled",false),"pinned dungeon screen: "+str(h.original_main_ui_status["dungeon_window"])): return
	ck(not LOADING.busy(w) and arrival.calls.is_empty() and hash_file()==snapshot,"opening the dungeon menu only presents the rows")
	if not await choose_hero(window): return
	if not ck(window.hero==0,"first exact hero selected"): return
	if not await challenge(window): return
	ck(window.is_open() and snapshot==hash_file() and w.ain_service.blessing==50 and w.dungeon_play.state==before,"controlled map refusal preserves original UI, live balance, ledger and file")
	ck(h.log_history.count(line)==count,"refused movement never presents the stage introduction")
	if not ck(arrival.calls.size()==1,"one attempt dispatched"): return
	print("ORIM_FIRST_ROUTE ",JSON.stringify({"target":arrival.calls[0].target,"bounds":arrival.calls[0].bounds,"balance":arrival.calls[0].balance}))
	ck(arrival.calls[0].target==48752 and arrival.calls[0].bounds==[32563,33093,32577,33107] and arrival.calls[0].balance==50,"destination uses the original rectangle and receives no advance debit")
	arrival.allow=true
	w.equipment_collections.test_save_writer=func(_path: String,_data: Dictionary)->Error:return ERR_CANT_CREATE
	if not await challenge(window): return
	w.equipment_collections.test_save_writer=Callable()
	ck(window.is_open() and not w.dungeon_play.save_blocked and snapshot==hash_file() and w.ain_service.blessing==50 and w.dungeon_play.state==before,"real Main save writer refusal is retryable and preserves bytes and attempt")
	ck(h.log_history.count(line)==count,"refused save never presents the stage introduction")
	if not await challenge(window): return
	var active: Dictionary=w.dungeon_play.state.active
	var persisted: Variant=JSON.parse_string(FileAccess.get_file_as_string(w.save_path()))
	ck(not window.is_open() and int(w.ain_service.blessing)==40 and arrival.calls.size()==3,"successful original entry closes menu and charges default fee once")
	ck(arrival.calls.all(func(call: Dictionary) -> bool: return bool(call.get("covered",false))),"every physical entry attempt starts after its loading cover is painted")
	# With the atlas of the hero's cut-in installed the cut-in says it, else the notice.
	var cut_in: bool=controller.orim_run_is_shown() and controller._orim_run_hud.cut_in.scene!=null
	ck(h.log_history.count(line)==count+1 and (h.message_label.text==line)!=cut_in,"committed entry logs the original introduction once and shows it once: "+("cut-in" if cut_in else "notice"))
	ck(int(active.get("land",0))==48752 and active.get("home",{}).get("land_id")==4 and int(active.get("orim",{}).get("character",0))==2 and int(active.get("orim",{}).get("hero_hp",0))==350,"original selected hero, destination, and return field stored")
	if not ck(persisted is Dictionary,"canonical save is readable"): return
	var ledger: Dictionary=persisted.get("source_dungeon_play",{})
	ck(int(persisted.get("ainhasad_state",{}).get("blessing",0))==40 and int(ledger.get("active",{}).get("land",0))==48752 and ledger.get("attempts",{}).values()==[1.0],"canonical save persisted both fee and exactly one attempt in the same file")
	ck(w.dungeon_play.restore(ledger) and int(w.dungeon_play.state.active.get("land",0))==48752,"existing save loader accepts the arrival ledger")
	ck(h.log_history.count(line)==count+1,"loading a current stage does not replay its introduction")
	print("ORIM_ENTRY_PERSISTED ",JSON.stringify({"initial_blessing":50,"saved_blessing":persisted.ainhasad_state.blessing,"attempts":ledger.attempts.values(),"land":active.get("land"),"hero_hp":active.get("orim",{}).get("hero_hp")}))
	# This test also supports earlier packs without the three project records.
	if controller._pack.manifest_sha256=="5cfa18bb592e9aeacbf1a2ea2a6a79e706c006c4b6318a9b10cf38da980b5be2":
		await check_minimap(ledger)

func check_minimap(saved: Dictionary) -> void:
	var play: RefCounted=w.dungeon_play
	var timers: RefCounted=h.get_node("Orim523Hud").minimap
	if not ck(timers.views.size()==3,"authored timers attached on entry and restored ledger"):return
	var start:=int(play.state.active.started)
	var snapshot:=hash_file()
	timers.update(controller,play,start)
	var previous_y: float=-1.0
	for spec: Array in [[1444,14580,8992,"03:40"],[1152,6644,312,"03:00"],[876,6644,264,"01:10"]]:
		var scene: Node2D=timers.views[spec[0]]
		var icon: Node2D=scene.source_nodes[spec[1]]
		var label: Node2D=scene.source_nodes[spec[2]]
		var at:=icon.get_global_transform_with_canvas().origin
		ck(icon.is_visible_in_tree() and root.get_visible_rect().has_point(at) and at.y>previous_y,"on-screen original icon order "+str(spec[0])+" "+str(at))
		previous_y=at.y
		ck(label.is_visible_in_tree() and label.get_meta("source_text").original_options.text==spec[3],"original clock "+str(spec[3]))
	var heal: Node2D=timers.views[876]
	timers.update(controller,play,start+69)
	ck(heal.source_nodes[264].get_meta("source_text").original_options.text=="00:01","one second to first healing sphere")
	timers.update(controller,play,start+70)
	ck(not heal.visible and hash_file()==snapshot,"unissued wave does not claim a spawn or write the save")
	for row: Dictionary in play.timeline(int(play.state.active.stage_id)):
		if int(row.Second)!=70 or play.rules.orim_actor_types.get(int(row.NpcClassID),"")!="HealingSphere":continue
		var key:=str(int(row.ID))+":1"
		if not ck(play.spawn_actor(row,int(row.NpcClassID),key),"stage actor issued"):return
		timers.update(controller,play,start+70)
		ck(not heal.visible,"same second does not redraw")
		timers.update(controller,play,start+71)
		ck(heal.is_visible_in_tree() and not heal.source_nodes[264].visible,"issued actor has icon only")
		var actor: Node=play.actors[key]
		actor.dead=true
		play.monster_died(actor,start+71)
		timers.update(controller,play,start+72)
		ck(play.state.active.events.has(key) and heal.source_nodes[264].visible and heal.source_nodes[264].get_meta("source_text").original_options.text=="01:18","consumed actor advances to next wave")
		break
	var run: Dictionary=play.state.active
	for entry: Dictionary in timers.timeline:
		if entry.role in ["OpalBox","MiddleBoss"]:run.events[entry.token]=true
	timers.update(controller,play,start+190)
	var box: Node2D=timers.views[1152]
	var boss: Node2D=timers.views[1444]
	ck(box.source_nodes[13148].is_visible_in_tree() and not box.source_nodes[6644].is_visible_in_tree() and box.source_nodes[8292].get_meta("source_text").original_options.text=="00:20","point box replaces the consumed opal box")
	ck(boss.source_nodes[6944].is_visible_in_tree() and not boss.source_nodes[14580].is_visible_in_tree() and boss.source_nodes[316].get_meta("source_text").original_options.text=="02:10","final boss replaces the defeated middle boss")
	for entry: Dictionary in timers.timeline:
		if entry.role=="MiddleBoss":run.events.erase(entry.token)
	timers.update(controller,play,start+320)
	ck(not boss.visible,"neither a delayed middle nor an overdue boss implies arrival")
	for row: Dictionary in play.timeline(int(run.stage_id)):
		if play.rules.orim_actor_types.get(int(row.NpcClassID),"")!="Boss":continue
		if not ck(play.spawn_actor(row,int(row.NpcClassID),str(int(row.ID))+":boss"),"priority final boss issued"):return
		timers.update(controller,play,start+321)
		ck(boss.source_nodes[6944].is_visible_in_tree() and not boss.source_nodes[316].visible,"live final boss wins over delayed middle")
		break
	timers.update(controller,play,start+420)
	ck(timers.views.values().all(func(node: Node2D) -> bool:return not node.visible),"deadline hides every slot")
	var prior: Node2D=timers.root
	play.state.active.status="finished"
	play.changed.emit()
	ck(not prior.visible and timers.views.is_empty(),"run departure hides and releases all three")
	await frames()
	ck(not is_instance_valid(prior) and play.restore(saved) and timers.views.size()==3,"reload remounts exactly one set")
	ck(hash_file()==snapshot,"minimap and ledger reads preserve the committed file")

## The first hero: Plus, his card in the original popup and 확인 (a pack
## without the popup's scenes takes him with Plus alone).
func choose_hero(window: RefCounted) -> bool:
	if not await tap(dungeon_button(window,"Nd_CardOff/Panel_Card/Btn_Plus"),"authored hero Plus"): return false
	var chooser: RefCounted=window._characters
	if chooser==null or not chooser.is_open(): return true
	var card: Dictionary=TREE.locate(chooser._card_scenes[0],chooser._card_outs[0],"Btn_Normal")
	if not await tap(area(card.player.source_nodes[card.offset]),"the first hero card"): return false
	return await tap(popup_button(chooser,"Btn_Yes"),"the hero popup's confirm")

func challenge(window: RefCounted) -> bool:
	if not await tap(dungeon_button(window,"Nd_Challenge/Btn_Challenge"),"authored Orim challenge"): return false
	await frames()
	var dialog: Control=h.get_node("Root").get_node_or_null("TwilightConfirmation")
	if not ck(dialog!=null and dialog.get_script().resource_path.ends_with("source_main_awakening_review.gd"),"authored confirmation opens"): return false
	ck(not LOADING.busy(w),"the authored confirmation appears before loading")
	if not await tap(dialog.confirm_button,"authored confirmation button"): return false
	for index: int in 240:
		await process_frame
		if get_first_node_in_group(LOADING.GROUP)==null:
			await frames()
			return true
	return ck(false,"transition did not settle before deadline")

func dungeon_button(window: RefCounted, suffix: String) -> Control:
	var node: Dictionary=TREE.locate(window._scene,window.node_keys(),suffix)
	return area(node.player.source_nodes.get(node.offset)) if node.get("ok",false) else null
