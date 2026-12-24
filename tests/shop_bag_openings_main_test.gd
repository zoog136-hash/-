extends "res://tests/bag_box_quantity_main_test.gd"
## Same ItemClass may be a bag receipt or a shop name balance. Test the
## latter through the actual HUD slot, original use button and keypad.
const SHOP=preload("res://scripts/shop/source523_cash_packages.gd")
const SLOTS=preload("res://scripts/ui/lineage_inventory_ui.gd")

func shop_key(id: int) -> String:
	for rec: Dictionary in world.catalog_db["아이템"]:
		if rec.get("source")==SHOP.TAG and rec.get("source_item_class_id")==id:
			return rec.name
	return ""

func prompt(name_key: String, detail:=false) -> RefCounted:
	world._update_hud()
	world.hud.refresh_inventory(world.inventory)
	if not await open_bag_button():return null
	await process_frame
	var view: RefCounted=_controller()._inventory_view
	var button: Control=view._hits.get(name_key,{}).get("control")
	if not ck(is_instance_valid(button),"shop slot "+name_key):return null
	tap(point(button))
	await process_frame
	if detail:
		tap(point(view._detail_area))
		await process_frame
		var tip: RefCounted=_controller().item_tooltip()
		if not ck(tip!=null and tip.is_open() and str(tip.get("reference"))==name_key,"detail for shop box"):return null
		await key(tip,"Repair_On/Button")
	else:tap(point(button))
	await process_frame
	if name_key==shop_key(346903):
		var owner: RefCounted=_model()
		if not ck(owner!=null and owner.is_open() and owner._rows.size()==5 and owner.chosen==-1,"shop reward before quantity"):return null
		var id:=0
		for row: Dictionary in owner._rows:
			if int(row.item_class_id)==2361:id=int(row.entity_id)
		if not _pick(id):return null
		# The choice window's own quantity row sets the count; no second keypad.
		await key(owner,"Nd_Amount/Btn_1")
		var keypad_popup: RefCounted=_controller().drop_confirm_popup()
		if not ck(owner.is_open() and owner.count==2 and _ok_text(owner)=="모두 확인 (2)" and (keypad_popup==null or not keypad_popup.is_open()),"two boxes in the shop choice itself"):return null
		return owner
	var popup: RefCounted=_controller().drop_confirm_popup()
	if not ck(popup!=null and popup.is_open() and popup.count()==1,"shop quantity defaults to one "+name_key):return null
	await key(popup,"Btn_No_2")
	if not ck(popup.count()==2,"typed two"):return null
	return popup

func confirm_choice() -> void:
	await _press("Btn_OK")
	for frame: int in 4:await process_frame

func installed() -> void:
	world.field_population.set_process(false)
	world.player.set_physics_process(false)
	world._clear_monsters()
	world.level=90
	world.gold=100000000
	var result: Dictionary=world.source_shop.buy(110142,3,1)
	var choice:=shop_key(346903)
	if not ck(result.get("delivered",false) and world.inventory.get(choice)==3,"three original select boxes"):return
	for i: int in 6:await process_frame
	var before:=_save_hash()
	var goods: Dictionary=world.inventory.duplicate(true)
	var popup:=await prompt(choice,true)
	if popup==null:return
	await _press("Btn_Cancel")
	ck(world.inventory==goods and before==_save_hash(),"cancel the counted choice")
	popup=await prompt(choice)
	if popup==null:return
	world._set_item_locked(choice,true)
	var locked:=_save_hash()
	await confirm_choice()
	ck(world.inventory==goods and locked==_save_hash() and popup.is_open(),"quote invalidated by lock: nothing opens, the choice stays")
	await _press("Btn_Cancel")
	ck(world.inventory==goods and (_model()==null or not _model().is_open()),"cancel after the refused choice")
	world._set_item_locked(choice,false)
	before=_save_hash()
	popup=await prompt(choice)
	if popup==null:return
	var slots:=SLOTS._slot_capacity_memo
	SLOTS._slot_capacity_memo=1
	await confirm_choice()
	SLOTS._slot_capacity_memo=slots
	if not ck(before==_save_hash() and world.inventory==goods,"no space preserves boxes"):return
	popup=await prompt(choice)
	if popup==null:return
	denied.clear()
	world.equipment_collections.test_save_writer=save_denied
	await confirm_choice()
	world.equipment_collections.test_save_writer=Callable()
	ck(not denied.is_empty() and world.inventory==goods and before==_save_hash(),"selected batch refuses failed save")
	popup=await prompt(choice)
	if popup==null:return
	# Two identical packages need only one new displayed stack.
	var bag: Control=world.hud.lineage_inventory_ui
	SLOTS._slot_capacity_memo=bag._project_entries(world.inventory,world.item_instances,world.ui_preferences.get("item_locks",{}),{},{}).size()+1
	var publishes: int=world.hud_publish_counts.full
	await confirm_choice()
	SLOTS._slot_capacity_memo=slots
	var delta: int=world.hud_publish_counts.full-publishes
	ck(delta<=1 and not _model().is_open(),"one HUD publish without repeated choice")
	print("SHOP_LIST_BENCH ",JSON.stringify({"scope":"box.shop_choice","count":2,"hud_full":delta}))
	var blue:=shop_key(2361)
	var black:=shop_key(2381)
	print("SHOP_SELECTION ",world.inventory.get(choice)," ",world.inventory.get(blue)," ",world.inventory.get(black)," ",_amount(2361)," ",_amount(2381))
	ck(world.inventory.get(choice)==1 and world.inventory.get(blue)==2 and world.inventory.get(black,0)==0,"two of the chosen original reward")
	reload_inventory()
	ck(world.inventory.get(choice)==1 and world.inventory.get(blue)==2 and world.inventory.get(black,0)==0,"choice reload")
	completed_choices=true
	for id: int in [365383,2351]:
		var chest:=shop_key(id)
		if not ck(not chest.is_empty(),"cash balance "+str(id)):return
		var bulk:bool="--bulk-box" in OS.get_cmdline_user_args()
		var qty:=40 if bulk else 2
		world.inventory[chest]=qty if bulk else 3
		goods=world.inventory.duplicate(true)
		before=_save_hash()
		var state: int=SHOP.rng.state
		popup=await prompt(chest)
		if popup==null:return
		denied.clear()
		world.equipment_collections.test_save_writer=save_denied
		await key(popup,"Btn_Select")
		world.equipment_collections.test_save_writer=Callable()
		ck(not denied.is_empty() and world.inventory==goods and before==_save_hash() and state==SHOP.rng.state,"failed save retains stock and stream")
		var expected:=RandomNumberGenerator.new()
		expected.state=state
		for n in qty:SHOP.roll_bag(SHOP.definition(id),SHOP.current_class(world),expected)
		popup=await prompt(chest)
		if popup==null:return
		if bulk:await key(popup,"Btn_Max")
		if not ck(popup.count()==qty,"full requested stock"):return
		await key(popup,"Btn_Select")
		for tick in 240:
			if not world.has_meta(BATCH.PENDING):break
			await process_frame
		print("SHOP_FIXED_RANDOM ",id," ",world.inventory.get(chest)," ",_amount(629)," ",_amount(320802))
		ck(world.inventory.get(chest,0)==(0 if bulk else 1) and _save_hash()!=before and SHOP.rng.state==expected.state,"all selected openings")
		# User decision 2026-12-20: #320802 is no longer excluded. Original
		# basis: 룸티스의 붉은빛 귀걸이 상자 #2351 (an option of 룸티스 귀걸이
		# 선택 상자 #346903) has the LuckyBag fixed rows #629 ×1 and 빛나는 장비
		# 강화 주문서 #320802 ×8, given as its original 523 stack.
		if id==2351:ck(_amount(629)==qty and _amount(320802)==8*qty and SHOP.definition(id).get("removed_entries",[]).is_empty(),"shop-specific equipment rewards with the original scrolls")
		else:ck(world.inventory.keys().any(func(k):return k!=chest and world.inventory[k]>goods.get(k,0)),"weighted grant received")
		var granted: Dictionary=world.inventory.duplicate(true)
		reload_inventory()
		ck(world.inventory==granted,"reloaded balances "+str(id))
	completed_normal=true
