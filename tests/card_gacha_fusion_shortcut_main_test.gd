extends "res://tests/card_gacha_pack_flip_test.gd"
## Installed UI52, blank profile. Reuse the real pack, slot and reel helpers.
var fusion_requests:=0
var releases:=0

func run() -> void:
	if OS.get_environment("XDG_DATA_HOME").is_empty() or FileAccess.file_exists("user://twilight_v20_save.json"):
		quit(2)
		return
	root.size=Vector2i(2048,919)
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
	var packs:=draw_packs(world)
	for category in ["변신","마법인형","성물"]:
		if not check(packs.has(category),"draw pack "+category):continue
		await exercise(world,packs[category],category)
		world.hud._close_workspace()
		await frames()
	world.queue_free()
	await frames()
	print("GACHA_SHORTCUT_RESULT ",JSON.stringify({"checks":checks,"failures":failures,"releases":releases,"fusion_requests":fusion_requests,"categories":evidence}))
	quit(0 if failures.is_empty() else 1)

func exercise(world: Node, key: String, category: String) -> void:
	var hud: Node=world.hud
	var controller: Node=hud.original_main_ui_controller
	world.inventory[key]=2
	world._update_hud()
	hud.refresh_inventory(world.inventory)
	if not hud.original_inventory_is_open():hud.toggle_inventory()
	await frames(20)
	var point:=await slot_point(hud,reference_of(world,key))
	if not check(point.is_finite(),"bag slot "+category):return
	await tap(point)
	await tap(point)
	await frames(20)
	var window: RefCounted=controller.feature_window("card_gacha_result")
	if not check(window!=null and window.is_open() and window.category==category,"real bag result "+category+" "+str(hud.original_main_ui_status.get("card_gacha_result_window",{}))):return
	check(world.inventory.get(key,0)==1,"exactly one pack debited")
	var guard: Node=hud.card_reveal_stage
	var before:=releases
	guard.tree_exited.connect(func():releases+=1)
	check(not window_point(window,WINDOW.FUSION_BUTTON).is_finite(),"no jump before opening")
	var open_point:=window_point(window,"Nd_ButtonSet/Btn_Open")
	if not check(open_point.is_finite(),"open all"):return
	await tap(open_point)
	var set_name: String=window.last_result.filled.set
	if not check(await wait_for_faces(window,set_name,window.last_result.filled.shown),"settled faces"):return
	await frames(6)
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
