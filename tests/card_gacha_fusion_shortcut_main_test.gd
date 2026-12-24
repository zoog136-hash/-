extends "res://tests/card_gacha_pack_flip_test.gd"
## Installed UI52, blank profile. Reuse the real pack, slot and reel helpers.
## --retry-pack tests one more pack after the first grant. Add --native-retry
## for three in a physical stack or --block-retry for a failed atomic writer.
## --only=마법인형 (also 변신 / 성물 / 스킬) isolates each deck. --quick taps
## Open All twice during the reel. --detail uses the item tooltip button.
var fusion_requests:=0
var releases:=0
const SUPPLY=preload("res://scripts/loot/patch523_item_inventory.gd")
var physical: bool="--native-retry" in OS.get_cmdline_user_args()

func run() -> void:
	if OS.get_environment("XDG_DATA_HOME").is_empty() or FileAccess.file_exists("user://twilight_v20_save.json"):
		quit(2)
		return
	root.size=Vector2i(1280,720) if "--standard" in OS.get_cmdline_user_args() else Vector2i(2048,919)
	var world: Node=load("res://Main.tscn").instantiate()
	root.add_child(world)
	current_scene=world
	world.set_process(false)
	world.save_timer=-100000
	check(QA.enter_game(world),"Main entry")
	world.player.set_physics_process(false)
	world.field_population.set_process(false)
	world._clear_monsters()
	await frames(20)
	world.hud.card_fusion_requested.connect(func(_category,_grade,_count):fusion_requests+=1)
	if "--ticket-choices" in OS.get_cmdline_user_args():
		await ticket_choices(world)
	else:
		var only:=""
		for arg in OS.get_cmdline_user_args():
			if arg.begins_with("--only="):only=arg.trim_prefix("--only=")
		check(only in ["","변신","마법인형","성물","스킬"],"known isolated pack")
		var packs:=draw_packs(world)
		for category in ["변신","마법인형","성물"]:
			if not only.is_empty() and category!=only:continue
			if not check(packs.has(category),"draw pack "+category):continue
			var key: String=packs[category]
			if "--card-box" in OS.get_cmdline_user_args():
				var id: int={"변신":364941,"마법인형":364951}.get(category,0)
				key=str(CASH.box_record(world,id).get("name",""))
				if not check(not key.is_empty() and preload("res://scripts/shop/shop_box_quantity.gd").card_bag(CASH.definition(id)),"original weighted card box"):continue
			if physical:
				var item_id:=int(world._find_catalog_item_record(key).source_item_class_id)
				key=str(CASH.shared_draw_pack(world,item_id).get("name",""))
				if not check(not key.is_empty() and issue(world,item_id,3),"supply actual stack "+category):continue
			await exercise(world,key,category)
			world.hud._close_workspace()
			await frames()
		if "--retry-pack" in OS.get_cmdline_user_args() and only in ["","스킬"]:
			if check(issue(world,176972,3 if physical else 2),"issue original knight packs"):
				await exercise(world,"스킬 카드 뽑기팩 (기사) · 원본#176972",WINDOW.SKILL_CATEGORY)
	world.queue_free()
	await frames()
	print("GACHA_SHORTCUT_RESULT ",JSON.stringify({"checks":checks,"failures":failures,"releases":releases,"fusion_requests":fusion_requests,"categories":evidence}))
	quit(0 if failures.is_empty() else 1)

func issue(world: Node, item_id: int, amount: int) -> bool:
	var grant: Dictionary=SUPPLY.stage(world,[{"item_class_id":item_id,"amount":amount,"bless_raw":1,"enchant":0}],{"kind":"isolated_fixture"})
	if not grant.get("ok",false):return false
	world.inventory=grant.overrides.inventory
	world.item_instances=grant.overrides.item_instances
	return true

# The normal loader reconciles old cash keys to physical packs of the same
# ItemClass. Check both keys after reload and do not count translated names.
func stock(world: Node, key: String, item_id: int) -> int:
	var native: String=CASH.shared_draw_pack(world,item_id).get("name","")
	return int(world.inventory.get(key,0))+(int(world.inventory.get(native,0)) if native!=key else 0)

func exercise(world: Node, key: String, category: String) -> void:
	var hud: Node=world.hud
	var controller: Node=hud.original_main_ui_controller
	if not physical and category!=WINDOW.SKILL_CATEGORY:world.inventory[key]=2
	var id:=int(world._find_catalog_item_record(key).source_item_class_id)
	world._update_hud()
	hud.refresh_inventory(world.inventory)
	if not hud.original_inventory_is_open():
		var menu: Node=controller._menu_scene.source_nodes[preload("res://scripts/ui/original_ui/source_main_menu_bindings.gd").INVENTORY]
		var owner: Control=menu.get_meta("source_button")._input_area
		await tap(owner.get_global_transform_with_canvas()*(owner.size*0.5))
		if not check(hud.original_inventory_is_open(),"inventory top button"):return
	await frames(20)
	var point:=await slot_point(hud,reference_of(world,key))
	if not check(point.is_finite(),"bag slot "+category):return
	var diamond:=int(world.inventory.get("다이아",0))
	var old_results:=grants(world,category)
	var before_setup := reveal_calls("card.ticket_reveal_setup")
	var before_skill := reveal_calls("card.skill_reveal_setup")
	print("BAG_START ",category," ",id," ",world.inventory.get(key,0))
	await tap(point)
	if "--detail" in OS.get_cmdline_user_args():
		var area: Control=controller._inventory_view._detail_area
		if not check(is_instance_valid(area),"real detail area"):return
		await tap(area.get_global_transform_with_canvas()*(area.size*0.5))
		var tip: RefCounted=controller.item_tooltip()
		if not check(tip!=null and tip.is_open(),"actual tooltip"):return
		var found: Dictionary=preload("res://scripts/ui/original_ui/source_main_named_tree.gd").locate(tip._scene,tip._out,"Repair_On/Button")
		if not check(found.ok,"use input"):return
		var control: Control=found.player.source_nodes[found.offset].get_meta("source_button")._input_area
		var use:=control.get_global_transform_with_canvas()*(control.size*.5)
		if not check(use.is_finite(),"사용"):return
		await tap(use)
	else:await tap(point)
	await frames(20)
	var window: RefCounted=controller.feature_window("card_gacha_result")
	if not check(window!=null and window.is_open() and window.category==category,"real bag result "+category+" "+str(hud.original_main_ui_status.get("card_gacha_result_window",{}))):return
	if physical and category==WINDOW.SKILL_CATEGORY:check(reveal_calls("card.skill_reveal_setup")==before_skill+1,"one common skill presentation")
	if physical:check(reveal_calls("card.ticket_reveal_setup")==before_setup+1,"ticket samples include the skill deck once")
	print("BAG_DEBIT ",category," ",world.inventory.get(key,0))
	check(world.inventory.get(key,0)==(2 if physical else 1),"exactly one pack debited")
	if physical:check(hud.lineage_inventory_ui.inventory==world.inventory,"first draw published the committed inventory")
	var guard: Node=hud.card_reveal_stage
	var before:=releases
	guard.tree_exited.connect(func():releases+=1)
	check(not window_point(window,WINDOW.FUSION_BUTTON).is_finite(),"no jump before opening")
	if "--retry-pack" in OS.get_cmdline_user_args():
		check(not window_point(window,WINDOW.RETRY_BUTTON).is_finite() and not window._retry(guard.get_instance_id()).get("ok",false),"sealed draw cannot retry")
	var open_point:=window_point(window,"Nd_ButtonSet/Btn_Open")
	if not check(open_point.is_finite(),"open all"):return
	await tap(open_point)
	if check(not window._pending_faces.is_empty(),"the cards are turning"):
		root.propagate_notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
		await process_frame
		await process_frame
		check(window.is_open() and window.page_open(),"the phone's back button waits while the cards turn")
	if "--quick" in OS.get_cmdline_user_args() and not window._pending_faces.is_empty():
		print("PRE_CLOSE ",window._pending_faces.size()," ",window.page_open())
		await tap(open_point)
		print("POST_CLOSE ",window.is_open())
		if not check(window.is_open(),"keep draw during pending faces"):return
	if not check(await settled(window),"settled faces"):return
	await frames(6)
	if "--retry-pack" in OS.get_cmdline_user_args():
		var again:=window_point(window,WINDOW.RETRY_BUTTON)
		if not check(again.is_finite() and root.get_visible_rect().has_point(again),"original reuse button "+category+" "+str(window._retry_key)):return
		await auto_option(window)
		if physical:
			var label:=node_of(window,WINDOW.RETRY_BUTTON+"/Normal/Label")
			check(label!=null and label.is_visible_in_tree() and str(label.get_meta("source_text").original_options.text)=="재사용","original physical retry label")
			var first: String=window._retry_key
			print("BAG_AGAIN ",category," ",again)
			var old: Callable=node_of(window,WINDOW.RETRY_BUTTON).get_meta("source_button")._activation
			check(first.begins_with(key+"@@@") and window._retry_item_id==id,"physical pack UID and class")
			var prior:=FileAccess.get_sha256(world.save_path())
			var initial:=grants(world,category)
			check(initial!=old_results,"first draw registered")
			await tap(again)
			await tap(again)
			check(hud.lineage_inventory_ui.inventory==world.inventory,"retry published one remaining pack")
			check(reveal_calls("card.ticket_reveal_setup")==before_setup+2,"only the successful retry records a new presentation")
			check(not old.call().get("ok",false) and world.inventory.get(key,0)==1 and FileAccess.get_sha256(world.save_path())!=prior and releases==before+1,"rapid second touch does not debit third pack")
			check(initial!=grants(world,category),"next draw registered")
			print("BAG_SECOND ",category," ",world.inventory.get(key,0))
			guard=hud.card_reveal_stage
			before=releases
			guard.tree_exited.connect(func():releases+=1)
			if not window.page_open():await tap(window_point(window,"Nd_ButtonSet/Btn_Open"))
			if not check(await settled(window) and window._retry_key==first and window._retry_item_id==id,"same stack reaches third use"):return
			await frames(6)
			again=window_point(window,WINDOW.RETRY_BUTTON)
		var count:=node_of(window,WINDOW.RETRY_BUTTON+"/Normal/Label_Num")
		check(count!=null and count.is_visible_in_tree() and str(count.get_meta("source_text").original_options.text)=="(소지수량 1)","one remaining")
		var retry: Callable=node_of(window,WINDOW.RETRY_BUTTON).get_meta("source_button")._activation
		var first_save:=FileAccess.get_sha256(world.save_path())
		var records:=grants(world,category)
		var slot: String=window._retry_key
		if category==WINDOW.SKILL_CATEGORY:
			check(slot.begins_with(key+"@@@") and not window_point(window,WINDOW.FUSION_BUTTON).is_finite(),"physical stack and no regular fusion")
			# Simulate a stale result for the namesake, non-droppable pack.
			check(CASH.label(354052)==CASH.label(id) and id==176972,"same title, distinct original IDs")
			window._retry_item_id=354052
			await tap(again)
			window._retry_item_id=id
			check(hud.card_reveal_stage==guard and first_save==FileAccess.get_sha256(world.save_path()) and world.inventory.get(key,0)==1,"wrong captured item ID refused")
			var uid:=slot.get_slice("@@@",1)
			var entry: Dictionary=world.item_instances[uid]
			world.item_instances.erase(uid)
			await tap(again)
			world.item_instances[uid]=entry
			check(hud.card_reveal_stage==guard and first_save==FileAccess.get_sha256(world.save_path()) and world.inventory.get(key,0)==1,"missing UID cannot use the aggregate balance")
		world.ui_preferences.item_locks[slot]=true
		await tap(again)
		check(window.is_open() and world.inventory.get(key,0)==1 and records==grants(world,category) and first_save==FileAccess.get_sha256(world.save_path()),"changed lock prevents debit")
		world.ui_preferences.item_locks.erase(slot)
		if "--block-retry" in OS.get_cmdline_user_args():
			hud._clear_message()
			var temp: String=world.save_path()+".tmp"
			var shop: Dictionary=world.source_shop.export_state()
			var shown: Array=window.results.duplicate(true)
			if not check(DirAccess.make_dir_absolute(temp)==OK,"block isolated writer"):return
			await tap(again)
			DirAccess.remove_absolute(temp)
			check(window.is_open() and hud.card_reveal_stage==guard and window.page_open() and shown==window.results and releases==before,"failed write keeps first reveal")
			check(world.inventory.get(key,0)==1 and records==grants(world,category) and first_save==FileAccess.get_sha256(world.save_path()) and shop==world.source_shop.export_state(),"failed write preserves grants, stream and balance")
			check(not hud.message_label.text.is_empty(),"refusal is visible")
			if category==WINDOW.SKILL_CATEGORY:
				check(not world.source_shop.save_blocked and world._save_game(true)==OK,"a write that left the file as it was does not stop saving")
			await tap(window_point(window,"Nd_TopMenu/Btn_Close"))
			await frames(4)
			check(releases==before+1 and not hud.is_card_reveal_busy() and not retry.call().get("ok",false),"dismiss after failure releases once")
			world._load_game(true)
			check(not world.source_save_blocked and not world.source_shop.save_blocked and stock(world,key,id)==1 and records==grants(world,category),"reload keeps first grant and unused second pack "+category+" stock "+str(stock(world,key,id)))
			evidence[category]=window.results.size()
			return
		await tap(again)
		await frames(12)
		if not check(window.is_open() and window.category==category and world.inventory.get(key,0)==0 and releases==before+1 and not window.page_open(),"one additional pack and fresh guard"):return
		check(window._auto_scene==null and node_of(window,WINDOW.OPTION)==null,"a dealt result opens without the 자동 사용 controls")
		var saved:=FileAccess.get_sha256(world.save_path())
		check(not saved.is_empty() and first_save!=saved and records!=grants(world,category),"second draw saved before reveal")
		if physical:check(hud.lineage_inventory_ui.inventory==world.inventory,"last draw published the exhausted stack")
		check(not retry.call().get("ok",false) and saved==FileAccess.get_sha256(world.save_path()),"stale callback cannot debit twice")
		await tap(window_point(window,"Nd_ButtonSet/Btn_Open"))
		if not check(await settled(window),"retry face reveal"):return
		var disabled:=node_of(window,WINDOW.RETRY_BUTTON+"/Disabled/Label_Num")
		check(disabled!=null and disabled.is_visible_in_tree() and str(disabled.get_meta("source_text").original_options.text)=="(소지수량 0)","zero remaining")
		var empty:=window_point(window,WINDOW.RETRY_BUTTON)
		if empty.is_finite():await tap(empty)
		check(saved==FileAccess.get_sha256(world.save_path()) and world.inventory.get(key,0)==0 and window.is_open(),"exhausted cannot debit or close")
		await tap(window_point(window,"Nd_TopMenu/Btn_Close"))
		await frames(4)
		check(not window.is_open() and not hud.is_card_reveal_busy(),"close releases the second guard")
		var after:=grants(world,category)
		print("BAG_LAST ",category," ",world.inventory.get(key,0)," diamonds ",int(world.inventory.get("다이아",0))-diamond)
		check(after!=old_results and int(world.inventory.get("다이아",0))==diamond,"new grants without diamond cost")
		world._load_game(true)
		check(not world.source_save_blocked and stock(world,key,id)==0 and grants(world,category)==after,"reload preserves both grants and debits")
		evidence[category]=window.results.size()
		return
	var dest:=window_point(window,WINDOW.FUSION_BUTTON)
	if not check(dest.is_finite() and root.get_visible_rect().has_point(dest),"on-screen fusion button "+category):return
	var icon:=node_of(window,WINDOW.FUSION_BUTTON+"/Icon")
	var label:=node_of(window,WINDOW.FUSION_BUTTON+"/Label")
	check(is_instance_valid(icon) and icon.is_visible_in_tree() and is_instance_valid(label) and label.is_visible_in_tree(),"original icon and label")
	var old_action: Callable=node_of(window,WINDOW.FUSION_BUTTON).get_meta("source_button")._activation
	var inventory: Dictionary=world.inventory.duplicate(true)
	var balance: int=world.gold
	var cards: Dictionary=hud.card_collection_state.duplicate(true)
	var digest:=FileAccess.get_sha256(world.save_path())
	await tap(dest)
	var fusion: RefCounted=controller.feature_window("card_fusion")
	if not check(fusion!=null and fusion.is_open() and fusion.category==category and hud.active_section=="card_fusion","correct native fusion screen "+category):return
	var mounted: int=fusion._scene.get_instance_id()
	check(not old_action.call().get("ok",false),"stale duplicate action rejected")
	await frames(12)
	check(not window.is_open() and not hud.is_card_reveal_busy() and releases==before+1,"one guard released")
	check(fusion._scene.get_instance_id()==mounted and fusion._registered.is_empty() and fusion_requests==0,"no second navigation or fusion")
	check(inventory==world.inventory and balance==world.gold and cards==hud.card_collection_state and digest!="" and digest==FileAccess.get_sha256(world.save_path()),"no re-draw, debit, reward or save")
	evidence[category]=window.results.size()

## The 자동 사용 controls come with the last opened card; a touch on the check
## swaps 재사용 for 자동 사용 and back without building the page again.
func auto_option(window: RefCounted) -> void:
	if not check(is_instance_valid(window._auto_scene),"the settled pack shows its options"):return
	var page: Node2D=window._scene
	for on: bool in [true,false]:
		var box: Dictionary=window._locate(window._auto_scene,window._auto_out,WINDOW.OPTION+"/Nd_Auto/Btn_"+("Off" if on else "On"))
		var area: Control=box.player.source_nodes[box.offset].get_meta("source_button")._input_area
		await tap(area.get_global_transform_with_canvas()*(area.size*0.5))
		var button: Dictionary=window._locate(window._auto_scene,window._auto_out,WINDOW.AUTO_BUTTON)
		check(window.auto_use==on and button.player.source_nodes[button.offset].is_visible_in_tree()==on and window_point(window,WINDOW.RETRY_BUTTON).is_finite()!=on and window._scene==page,"a touch turns 자동 사용 "+str(on))

func grants(world: Node, category: String) -> Dictionary:
	if category==WINDOW.SKILL_CATEGORY:return world.skill_cards523.state.get("owned",{}).duplicate(true)
	return world.card_draw_fusion.export_state().duplicate(true)

func settled(window: RefCounted) -> bool:
	if window.category!=WINDOW.SKILL_CATEGORY:
		return await wait_for_faces(window,window.last_result.filled.set,window.last_result.filled.shown)
	var timeout:=create_timer(10.0)
	while window.is_open() and timeout.time_left>0.0:
		if window.page_open() and window._pending_faces.is_empty():
			for pair: Array in window.page_cells():
				var cell: String="%s/Card_%02d"%[window.last_result.filled.set,pair[1]]
				var player: Node2D=GRADE_FX.project(window,window._scene,window._out,cell)
				var face: Node2D=player.find_child("SkillCardResultFace",true,false) if player!=null else null
				if face==null or not face.is_visible_in_tree():return false
			return true
		await process_frame
	return false

## --retry-pack --native-retry --quick --detail --ticket-choices
## Use actual inventory receipts, including the two canonical period aliases.
func ticket_choices(world: Node) -> void:
	if not check(physical and "--retry-pack" in OS.get_cmdline_user_args(),"requires physical retry mode"): return
	for pair: Array in [[361152,"변신"],[361162,"마법인형"],[361172,"성물"],[181043,"변신"],[181063,"마법인형"]]:
		var id: int=pair[0]
		var previous: Dictionary=world.item_instances.duplicate()
		if not check(issue(world,id,3),"grant top-grade pack "+str(id)): continue
		var added: Array=[]
		for uid: String in world.item_instances:
			if not previous.has(uid): added.append(uid)
		if not check(added.size()==1,"one physical receipt "+str(id)): continue
		var key: String=world.item_instances[added[0]].name
		await exercise(world,key,pair[1])
		check(world.inventory.get(key,0)==0,"exhausted on reload "+str(id))
		world.hud._close_workspace()
		await frames()
