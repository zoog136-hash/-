extends "res://tests/shop_bag_openings_main_test.gd"
## Use --require-box-ui on a fresh mounted game, --partial for the overflow case.
## Only the capacity memo is narrowed. Item definitions, taps, receipts, RNG,
## slot projection and save/load are the normal Main owners.
func slots()->int:
	return world.hud.lineage_inventory_ui._project_entries(world.inventory,world.item_instances,world.ui_preferences.get("item_locks",{}),{},{}).size()


func open_two(id: int, all_boxes: bool = false, expected: int = 2) -> void:
	await _bag_action(id)
	if id == SELECT_BOX:
		var chooser: RefCounted = _model()
		if not ck(chooser != null and chooser.is_open(),"original reward chooser"): return
		for row: Dictionary in chooser._rows:
			if int(row.item_class_id)==CHOICE_ID:
				if not _pick(int(row.entity_id)):return
		# The choice window's own quantity row; no second keypad.
		await key(chooser,"Nd_Amount/Btn_Max" if all_boxes else "Nd_Amount/Btn_1")
		ck(chooser.count==expected,"requested quantity")
		var confirm:Dictionary=POPUP.NamedTree.locate(chooser._scene,chooser._out,"Btn_OK")
		if not ck(confirm.get("ok",false),"confirm bound"):return
		await tap_twice(id,point(confirm.player.source_nodes[confirm.offset].get_meta("source_button")._input_area))
		return
	var popup: RefCounted = _controller().drop_confirm_popup()
	if not ck(popup!=null and popup.is_open(),"real keypad"):return
	await key(popup,"Btn_Max" if all_boxes else "Btn_No_2")
	ck(popup.count()==expected,"requested quantity")
	var node: Dictionary=POPUP.NamedTree.locate(popup._scene,popup._out,"Btn_Select")
	if not ck(node.get("ok",false),"confirm bound"):return
	await tap_twice(id,point(node.player.source_nodes[node.offset].get_meta("source_button")._input_area))

func tap_twice(id: int, target: Vector2) -> void:
	tap(target)
	tap(target)
	for frame in 4:await process_frame
	print("PLAY_OPEN ",id," slots=",slots()," cap=",SLOTS._slot_capacity_memo," boxes=",_amount(id)," rewards=",_amount(CHOICE_ID)," equip=",_amount(629)," scroll=",_amount(320802)," msg=",world.hud.message_label.text.left(65))

func installed() -> void:
	world.field_population.set_process(false)
	world.player.set_physics_process(false)
	world._clear_monsters()
	world.level=90
	world.gold=100000000
	if "--partial" in OS.get_cmdline_user_args():
		await partial_and_max()
		return
	if not _issue(SELECT_BOX,5) or not _issue(CHOICE_ID,1):return
	if not await open_bag_button():return
	var initial: int = SLOTS._slot_capacity_memo
	var full := slots()
	SLOTS._slot_capacity_memo = full
	await open_two(SELECT_BOX)
	ck(_amount(CHOICE_ID)==3 and _amount(SELECT_BOX)==3 and slots()==full,"zero spare slots, existing pile")
	reload_inventory()
	ck(_amount(CHOICE_ID)==3 and _amount(SELECT_BOX)==3,"folded reward survives reload")
	var held:=_proof(CHOICE_ID)
	world._set_item_locked(held.name+"@@@"+held.uid,true)
	var before:=_save_hash()
	var state: int=world.rng.state
	await open_two(SELECT_BOX)
	ck(before==_save_hash() and world.rng.state==state and _amount(SELECT_BOX)==3,"locked stack cannot absorb new items")
	SLOTS._slot_capacity_memo=full+1
	await open_two(SELECT_BOX)
	ck(_amount(CHOICE_ID)==5 and _amount(SELECT_BOX)==1 and slots()==full+1,"one free for two unlocked awards")
	SLOTS._slot_capacity_memo=initial
	reload_inventory()
	if not _issue(NORMAL_BOX,2) or not _issue(320802,1):return
	world._update_hud()
	full=slots()
	before=_save_hash()
	state=world.rng.state
	SLOTS._slot_capacity_memo=full
	await open_two(NORMAL_BOX,true)
	ck(before==_save_hash() and world.rng.state==state and _amount(NORMAL_BOX)==2 and _amount(629)==0,"two separate equipment slots cannot fit one")
	SLOTS._slot_capacity_memo=full+1
	await open_two(NORMAL_BOX,true)
	SLOTS._slot_capacity_memo=initial
	ck(_amount(NORMAL_BOX)==0 and _amount(629)==2 and _amount(320802)==17 and slots()==full+1,"last box frees a slot and scrolls fold")
	reload_inventory()
	ck(_amount(629)==2 and _amount(320802)==17,"normal rewards persist once")
	completed_normal=true
	completed_choices=true

func partial_and_max() -> void:
	# #181043 has MaxStackAmount 999. Exhaust a 1001-box stack, first
	# filling an existing partial pile, then creating one new pile.
	var cap := int(SRC.row("ItemClass",CHOICE_ID).MaxStackAmount)
	if not ck(cap==999,"installed stack limit"):return
	if not _issue(SELECT_BOX,cap+2) or not _issue(CHOICE_ID,cap-1):return
	world._update_hud()
	if not await open_bag_button():return
	var full:=slots()
	var initial:int=SLOTS._slot_capacity_memo
	var before:=_save_hash()
	for slack in [0,1]:
		SLOTS._slot_capacity_memo=full+slack
		await open_two(SELECT_BOX,true,cap+2)
		if slack==0:
			ck(_save_hash()==before and _amount(SELECT_BOX)==cap+2 and _amount(CHOICE_ID)==cap-1,"missing one slot rejects whole batch")
	SLOTS._slot_capacity_memo=initial
	reload_inventory()
	var seen: Array[int]=[]
	for uid:String in world.item_instances:
		var row: Dictionary=world.item_instances[uid]
		if int(row.get(STACK.RECEIPT,{}).get("item_class_id",0))==CHOICE_ID:
			seen.append(int(STACK.proof(world,uid).remaining))
	seen.sort()
	print("PLAY_CAP ",seen," slots ",slots()," full ",full)
	ck(seen==[1,999,999] and slots()==full+1 and _amount(SELECT_BOX)==0,"partial filled and original cap respected")
	completed_normal=true
	completed_choices=true
