extends "res://tests/quickslot_register523_main_test.gd"
## Run with the installed 523 definitions/UI and an isolated user directory.
const STORAGE = preload("res://scripts/ui/original_ui/source_main_storage_window.gd")
const POPUP = preload("res://scripts/ui/original_ui/source_main_drop_popup.gd")
const TREE = preload("res://scripts/ui/original_ui/source_main_named_tree.gd")
const SUPPLY = preload("res://scripts/loot/patch523_item_inventory.gd")
const MERGE = preload("res://scripts/loot/native_stack_merge.gd")
const SOURCE = preload("res://scripts/resources/current523_definition_rows.gd")
const POTION := 233

func _button_for(node: Node, method: String, args: Array) -> Control:
	var source: Variant=node.get_meta("source_button") if node.has_meta("source_button") else null
	if is_instance_valid(source):
		var callback: Callable=source._activation
		if callback.is_valid() and str(callback.get_method())==method and callback.get_bound_arguments()==args and source._input_area.is_visible_in_tree():
			return source._input_area
	for child: Node in node.get_children():
		var found: Control=_button_for(child,method,args)
		if found!=null:return found
	return null

func _hit(control: Control, label: String) -> bool:
	var point: Vector2=center(control)
	if not check(root.get_visible_rect().has_point(point),"visible touch target: "+label):return false
	await tap(point)
	return true

func _slot(storage: RefCounted, side: String, reference: String) -> Control:
	for index: int in storage.rows(side).size():
		if STORAGE.reference_of(storage.rows(side)[index])==reference:return _button_for(storage._scene,"_slot_pressed",[side,index])
	return null

func _popup_button(popup: RefCounted, path: String) -> Control:
	var located: Dictionary=TREE.locate(popup._scene,popup._out,path)
	if not located.get("ok",false):return null
	var node: Node=located.player.source_nodes[located.offset]
	return node.get_meta("source_button")._input_area if node.has_meta("source_button") else null

func _key(storage: RefCounted, path: String) -> Control:
	var located: Dictionary=TREE.locate(storage.calculator._scene,storage.calculator._out,path)
	return located.player.source_nodes[located.offset].get_meta("source_button")._input_area if located.get("ok",false) else null

## After a tap on a slot: a stack asks its count on the original keypad, a
## single piece is in the cart already. Then 모두 맡기기 / 모두 찾기 moves the cart
## (`cancel`: a tap on the cart slot takes the item out instead).
func _answer(controller: Node, direction: String, count: int, cancel: bool=false) -> bool:
	var storage: RefCounted=controller._storage_window
	if storage.calculator.is_open():
		for digit: String in str(count):
			if not await _hit(_key(storage,"Nd_Keypad/Btn_No_"+digit),"quantity digit"):return false
		if not check(storage.calculator.value==count,"the chosen quantity is displayed"):return false
		if not await _hit(_key(storage,"Btn_Select"),"keypad confirmation"):return false
	await frames(2)
	var lines: Array=storage.cart.lines
	if not check(storage.cart.side==("bag" if direction=="deposit" else "store") and lines.size()==1 and int(lines[0].quantity)==count,"the cart holds %d for %s: %s" % [count,direction,lines.map(func(line: Dictionary) -> Array:return [line.name,line.quantity])]):return false
	if cancel:
		if not await _hit(_button_for(storage.cart.scene,"_cart_removed",[lines[0].name,lines[0].id]),"cart slot"):return false
		return check(storage.cart.lines.is_empty(),"the item is out of the cart again")
	return await _hit(_button_for(storage._scene,"_cart_move",[]),"모두 맡기기 / 모두 찾기")

func run() -> void:
	root.size=Vector2i(1280,720)
	if not check(not FileAccess.file_exists("user://twilight_v20_save.json"),"disposable Main profile"):_finish_storage();return
	var world: TwilightWorld=load("res://Main.tscn").instantiate()
	root.add_child(world)
	current_scene=world
	world.set_process(false)
	world.player.set_physics_process(false)
	world.field_population.set_process(false)
	world.save_timer=-100000
	if check(QA.enter_game(world,"기사"),"normal Main entry"):
		await frames()
		await _exercise_storage(world)
	world.queue_free()
	await frames()
	_finish_storage()

## A failed write that did change the file is uncertain: nothing moves here,
## the owner locks and every later save waits for a reload of a trusted file.
func _uncertain_save(world: TwilightWorld, controller: Node, storage: RefCounted, item: String) -> void:
	world.hud.open_warehouse()
	await frames()
	var held: Array=[world.warehouse.stacks.get(item,0),world.inventory.get(item,0)]
	var trusted: PackedByteArray=FileAccess.get_file_as_bytes(world.save_path())
	var rows: Array=storage.rows("bag").filter(func(row: Dictionary)->bool:return row.name==item and int(row.count)>=2)
	if not check(not rows.is_empty() and await _hit(_slot(storage,"bag",STORAGE.reference_of(rows[0])),"bag stack for the uncertain save"),"a bag stack of two or more"):return
	world.equipment_collections.test_save_writer=func(path: String, data: Dictionary) -> Error:
		data["gold"]=int(data.get("gold",0))+1
		var out:=FileAccess.open(path,FileAccess.WRITE)
		out.store_string(JSON.stringify(data))
		out.close()
		return ERR_CANT_CREATE
	var answered: bool=await _answer(controller,"deposit",2)
	world.equipment_collections.test_save_writer=Callable()
	if not answered:return
	check([world.warehouse.stacks.get(item,0),world.inventory.get(item,0)]==held and FileAccess.get_file_as_bytes(world.save_path())!=trusted and not world.patch523_owner_state_problem.is_empty() and world._save_game(true)!=OK,"a changed file moves nothing, locks the owner and stops saving: "+world.patch523_owner_state_problem)
	var file:=FileAccess.open(world.save_path(),FileAccess.WRITE)
	file.store_buffer(trusted)
	file.close()
	world._load_game(true)
	await frames()
	check(world.patch523_owner_state_problem.is_empty() and [world.warehouse.stacks.get(item,0),world.inventory.get(item,0)]==held and world._save_game(true)==OK,"the trusted save clears the transfer protection with the same counts")

func _finish_storage() -> void:
	print("ORIGINAL_STORAGE_TRANSFER_MAIN_RESULT ",JSON.stringify({"checks":checks,"failures":failures,"evidence":evidence}))
	quit(0 if failures.is_empty() else 1)

func _exercise_storage(world: TwilightWorld) -> void:
	var archive: String=OS.get_environment("TWILIGHT_INVENTORY_CONTROLS_DEFINITIONS")
	if not archive.is_empty() and SOURCE.identity().is_empty():
		OS.set_environment("TWILIGHT_PATCH523_CONTENT",archive)
		SOURCE.reset()
		world.skill_awakening=world.SKILL_AWAKENING.new()
		world.skill_awakening.configure(world)
	var potion: Dictionary=world.source_item_definition(POTION).get("native_record",{})
	if not check(SOURCE.identity().get("source_sha256")==SOURCE.SOURCE_SHA and not potion.is_empty(),"verified original potion definition"):return
	if world._catalog_item_from_source_id(str(potion.sourceId)).is_empty():
		world.catalog_db["아이템"].append(potion)
		world._index_catalog_item_sources()
	var grants: Array=[{"item_class_id":POTION,"amount":4,"bless_raw":1,"enchant":0}]
	var issued: bool=SUPPLY.commit(world,grants,{"kind":"warehouse_ui_test"})
	if not issued:
		var staged: Dictionary=SUPPLY.stage(world,grants,{"kind":"warehouse_ui_test"})
		var reason: String=str(staged.get("error","")) if not staged.get("ok",false) else error_string(world._save_game(false,staged.overrides,{},true))
		print("ORIGINAL_STORAGE_TEST_SETUP ",reason," / ",world.hud.message_label.text)
	if not check(issued,"four authentic potions are owned by the disposable character"+("" if issued else " / "+world.hud.message_label.text)):return
	var uid: String=""
	var item: String=""
	for candidate: String in world.item_instances:
		var row: Dictionary=world.item_instances[candidate]
		if int(row.get("record",{}).get("source_item_class_id",0))==POTION:
			uid=candidate
			item=str(row.name)
			break
	if not check(not uid.is_empty(),"the issued physical stock exists"):return
	var reference: String=item+"@@@"+uid
	var hud: Node=world.hud
	var controller: Node=hud.original_main_ui_controller
	hud.open_warehouse()
	await frames()
	if not check(controller.storage_window_is_open(),"authored warehouse opens through Main HUD"):return
	var storage: RefCounted=controller._storage_window
	var initial: int=int(world.inventory.get(item,0))
	var disk: String=FileAccess.get_sha256(world.save_path())
	var bulk_deposit: Control=_button_for(storage._scene,"_batch_requested",["bag"])
	var bulk_withdraw: Control=_button_for(storage._scene,"_batch_requested",["store"])
	if not check(is_instance_valid(bulk_deposit) and is_instance_valid(bulk_withdraw) and not bulk_deposit.get_global_rect().intersects(bulk_withdraw.get_global_rect()),"both original warehouse bulk actions are independently visible"):return
	var owned_slot: Control=_slot(storage,"bag",reference)
	if not check(is_instance_valid(owned_slot),"owned depot slot has a native touch control"):return
	var start: Vector2=center(owned_slot)
	await gesture(start,start+Vector2(0,-34),0)
	check(storage._scrollers.bag.moved>12.0 and not controller.drop_confirm_is_open(),"drag beginning on an owned slot is forwarded without depositing")
	# Restore the first page before testing the same slot's fresh tap.
	await gesture(start+Vector2(0,-34),start,0)
	# Keep the warehouse assets present and remove only the keypad from this fixture.
	var scenes: Dictionary=controller._pack.manifest.scenes
	var review: Variant=scenes.get(POPUP.KEYPAD)
	if not check(review is Dictionary,"authored keypad resource was admitted"):return
	scenes.erase(POPUP.KEYPAD)
	var touched: bool=await _hit(_slot(storage,"bag",reference),"tap with the original keypad asset absent")
	scenes[POPUP.KEYPAD]=review
	if not check(touched and not storage.calculator.is_open() and storage.cart.lines.is_empty() and hud.get_node_or_null("Root/TwilightConfirmation")==null,"missing original popup keeps the warehouse open without a substitute dialog"):return
	check(world.warehouse.stacks.get(item,0)==0 and world.inventory.get(item,0)==initial and FileAccess.get_sha256(world.save_path())==disk,"missing original popup leaves both sides and the save intact")
	if not await _hit(_button_for(storage._scene,"_batch_requested",["bag"]),"original warehouse bulk deposit button"):return
	var batch: Node=hud.get_node_or_null("Root/TwilightConfirmation")
	if not check(is_instance_valid(batch) and batch.get_script().resource_path.ends_with("source_main_awakening_review.gd"),"bulk deposit opens the authored common review"):return
	if not await _hit(batch.cancel_button,"original bulk review cancellation"):return
	check(world.warehouse.stacks.get(item,0)==0 and world.inventory.get(item,0)==initial and FileAccess.get_sha256(world.save_path())==disk,"cancelling bulk deposit preserves both sides and the save")
	if not await _hit(_slot(storage,"bag",reference),"original inventory grid slot"):return
	if not await _answer(controller,"deposit",2,true):return
	check(world.warehouse.stacks.get(item,0)==0 and world.inventory.get(item,0)==initial and FileAccess.get_sha256(world.save_path())==disk,"cancelling preserves owned stock and disk bytes")
	if not await _hit(_slot(storage,"bag",reference),"retry the same owned stock"):return
	world.background_save_enabled=true
	if not check(world._save_game(true,{},{},false,true)==OK and world.background_save_pending(),"a real autosave is pending when confirming the exact selection"):return
	if not await _answer(controller,"deposit",3):return
	var cart: RefCounted=storage.cart
	if not check(cart.lines.size()==1 and int(cart.lines[0].quantity)==3 and world.warehouse.stacks.get(item,0)==0 and world.inventory.get(item,0)==initial,"a busy save retains the item and quantity for an explicit retry"):return
	world._finish_background_save(true)
	check(cart.lines.size()==1 and world.warehouse.stacks.get(item,0)==0,"autosave completion alone never transfers an item")
	if not await _hit(_button_for(storage._scene,"_cart_move",[]),"모두 맡기기 after the autosave"):return
	check(world.warehouse.stacks.get(item,0)==3 and world.inventory.get(item,0)==initial-3,"confirmation transfers exactly three units")
	var rows: Array=storage.rows("store").filter(func(row: Dictionary)->bool:return row.name==item)
	if not check(rows.size()==1 and rows[0].count==3 and not str(rows[0].instance_id).is_empty(),"warehouse shows the exact physical child stack"):return
	var stored: String=STORAGE.reference_of(rows[0])
	disk=FileAccess.get_sha256(world.save_path())
	if not await _hit(_button_for(storage._scene,"_batch_requested",["store"]),"bulk withdrawal without changing the active tab"):return
	batch=hud.get_node_or_null("Root/TwilightConfirmation")
	if not check(is_instance_valid(batch),"bulk withdrawal opens its review"):return
	if not await _hit(batch.cancel_button,"bulk withdrawal cancellation"):return
	check(world.warehouse.stacks.get(item,0)==3 and FileAccess.get_sha256(world.save_path())==disk,"cancelling withdrawal leaves the stored stock intact")
	if not await _hit(_slot(storage,"store",stored),"stored physical row"):return
	world.source_save_blocked=true
	var answered: bool=await _answer(controller,"withdraw",2)
	world.source_save_blocked=false
	if not answered:return
	check(world.warehouse.stacks.get(item,0)==3 and world.inventory.get(item,0)==initial-3 and FileAccess.get_sha256(world.save_path())==disk,"failed save retains both sides and the file")
	# 32d8f6534 (2026-12-22): a file that stayed as it was refuses the move only.
	check(str(hud.message_label.text).ends_with("저장에 실패했습니다. 아이템은 그대로입니다.") and world.patch523_owner_state_problem.is_empty(),"the player reads that nothing moved and no owner is locked: %s / %s" % [hud.message_label.text,world.patch523_owner_state_problem])
	if not await _hit(_slot(storage,"store",stored),"retry without a reload"):return
	if not await _answer(controller,"withdraw",2):return
	check(world.warehouse.stacks.get(item,0)==1 and world.inventory.get(item,0)==initial-1,"withdrawal transfers exactly two units")
	world._load_game(true)
	await frames()
	check(world.warehouse.stacks.get(item,0)==1 and world.inventory.get(item,0)==initial-1,"both stock counts survive a second reload")
	# Loading may fold the bag portions together. The moved parent remains in
	# the live bag or in the verified merge journal of the replacement stack.
	var origin_kept: bool=world.item_instances.has(uid)
	for event: Dictionary in world.consumable_service.export_state().get(MERGE.MERGES,{}).values():
		for component: Dictionary in event.components:
			if component.physical_id==uid:origin_kept=true
	check(origin_kept,"the original physical parent's provenance survives the reload")
	await _uncertain_save(world,controller,storage,item)
	hud.open_warehouse()
	await frames()
	if not await _hit(_button_for(storage._scene,"_batch_requested",["store"]),"bulk withdraw the last stored unit"):return
	batch=hud.get_node_or_null("Root/TwilightConfirmation")
	if not check(is_instance_valid(batch),"bulk withdrawal is reviewed before movement"):return
	if not await _hit(batch.confirm_button,"confirm bulk withdrawal"):return
	check(int(world.warehouse.stacks.get(item,0))==0 and int(world.inventory.get(item,0))==initial,"bulk withdrawal returns the last unit once")
	evidence["viewport"]=str(root.size)
	var bound: Dictionary=SOURCE.row("ConstantData",54841)
	if not check(bound.get("Name")=="AccountStorageMaxCount" and str(bound.get("Value"))=="40","523 account storage batch limit"):return
	# Real physical receipts, one per visible row, not 41 units of one row.
	var lot: Array=[]
	for n: int in 41:lot.append({"item_class_id":POTION,"amount":1,"bless_raw":1,"enchant":0})
	var supplied: Dictionary=SUPPLY.stage(world,lot,{"kind":"warehouse_ui_test"},true)
	if not check(supplied.get("ok",false),"stage original warehouse receipts"):return
	for id: String in supplied.overrides.item_instances:
		if not world.item_instances.has(id):world.warehouse.instances[id]=supplied.overrides.item_instances[id]
	world.warehouse.stacks[item]=41
	if not check(world._save_game(true)==OK,"save isolated warehouse setup"):return
	storage.refresh()
	await frames()
	var ordered: Array=storage.rows("store")
	if not check(ordered.size()==41,"forty-one physical rows visible"):return
	var last: String=ordered.back().instance_id
	disk=FileAccess.get_sha256(world.save_path())
	for cancel: bool in [true,false]:
		if not await _hit(_button_for(storage._scene,"_batch_requested",["store"]),"bulk withdrawal with an extra row"):return
		batch=hud.get_node_or_null("Root/TwilightConfirmation")
		if not check(is_instance_valid(batch),"review the first 40 rows"):return
		evidence["review"]=batch._pages[0]
		check(batch._pages[0].begins_with("40개"),"confirmation must name the real withdrawal count")
		if not await _hit(batch.cancel_button if cancel else batch.confirm_button,"cancel then confirm batch"):return
		if cancel:check(world.warehouse.stacks.get(item)==41 and FileAccess.get_sha256(world.save_path())==disk,"cancel leaves all 41 rows and save intact")
	evidence["remaining"]=world.warehouse.stacks.get(item,0)
	check(world.warehouse.instances.has(last) and world.warehouse.stacks.get(item,0)==1 and world.inventory.get(item,0)==initial+40,"only the top 40 move, last ID retained")
	world._load_game(true)
	await frames()
	check(world.warehouse.stacks.get(item,0)==1 and world.inventory.get(item,0)==initial+40,"batch and remainder survive disk reload")
