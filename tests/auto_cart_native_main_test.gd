extends "res://tests/bag_box_quantity_main_test.gd"
## Installed UI52 + disposable profile. No changes to startup producer inputs.
const Review=preload("res://scripts/ui/original_ui/source_main_awakening_review.gd")
var h:Node
func run()->void:
	if OS.get_environment("XDG_DATA_HOME").is_empty() or FileAccess.file_exists("user://twilight_v20_save.json"):
		quit(2)
		return
	var logger:=ScriptErrors.new()
	OS.add_logger(logger)
	root.size=Vector2i(2048,919)
	world=load("res://Main.tscn").instantiate()
	root.add_child(world)
	world.set_process(false)
	world.save_timer=-100000
	if ck(QA.enter_game(world),"Main"):
		h=world.hud
		for i in 120:
			if _controller()!=null and world.loading_readiness().get("ready",false):break
			await process_frame
		world.player.set_physics_process(false)
		world.field_population.set_process(false)
		world._clear_monsters()
		await QA.wait_for_aden_source(self,world)
		ck(await carts(),"both transfers")
		h._close_workspace()
		await process_frame
		ck(await category_review(),"equipment review")
		h._close_workspace()
		await process_frame
		ck(await reservation(),"maintenance confirmation")
		h._close_workspace()
		await process_frame
	world.queue_free()
	await process_frame
	OS.remove_logger(logger)
	for err in logger.errors:ck(false,err)
	print("AUTO_CART_NATIVE_RESULT ",JSON.stringify({"checks":checks,"failures":failures}))
	quit(0 if failures.is_empty() else 1)

func modal():
	return h.get_node_or_null("Root/TwilightConfirmation")

func answer(yes:bool,action:String)->bool:
	await process_frame
	var b=modal()
	if not ck(b is Review and b._scene.source_member=="UI/CommonUi/Common_MessageBox.csb","checked 523 message"):return false
	if not ck(b._pages[-1].contains(action),"final step names the operation "+action):return false
	var disk=_save_hash()
	if not yes:tap(point(b.cancel_button))
	else:
		for page in b._pages.size():
			ck(disk==_save_hash(),"nothing saved before last page")
			tap(point(b.confirm_button))
			await process_frame
	await process_frame
	return ck(modal()==null,"dismissed")

func carts()->bool:
	var item=""
	for key_:String in world.inventory:
		if int(world._find_catalog_item_record(key_).get("source_item_class_id",0))==385:
			item=key_
			break
	if not ck(not item.is_empty(),"potion #385"):return false
	var held=int(world.inventory[item])
	world.inventory[item]+=3
	if not ck(world._save_game(true)==OK,"save loose test quantities"):return false
	for sale in [true,false]:
		var mode:String="sell" if sale else "deposit"
		var action:String="모두 팔기" if sale else "모두 맡기기"
		h._open_window("sell" if sale else "warehouse","이동","")
		var view=preload("res://scripts/ui/renewal_sell.gd").new() if sale else preload("res://scripts/ui/renewal_warehouse.gd").new()
		h.workspace.mount(view)
		h.transaction_view=view
		view.configure(h)
		for i in 6:await process_frame
		var controls=view.auto_controls
		if not sale:
			ck(world.inventory[item]==held,"preserve receipts")
			for entry in view.entries:
				if int(world._find_catalog_item_record(entry.name).get("source_item_class_id",0))==239:
					item=entry.name
					break
			if not ck(world.inventory.get(item,0)>=3 and not world.inventory_automation._protected(item,"","deposit"),"storable scroll"):return false
		for index in view.entries.size():
			if str(view.entries[index].name)==item:
				view.listing.select(index)
				view.listing.item_selected.emit(index)
				break
		if not ck(str(controls.target.get("name",""))==item,"select registered potion"):return false
		var before=int(world.inventory[item])
		controls.keep.value=before-3
		tap(point(controls.select_button))
		for i in 4:await process_frame
		if not ck(world.inventory_automation.contains(mode,item,""),"register "+mode+" "+str(point(controls.select_button))+" "+str(controls.select_button.disabled)):return false
		var preview=world.inventory_automation.preview(mode)
		if not ck(preview.ok and preview.cart.size()==1 and preview.cart[0].quantity==3,"three loose units "+str(preview.get("skipped",[]))):return false
		var disk=_save_hash()
		var funds=world.gold
		var kept=world.warehouse.stacks.get(item,0)
		for yes in [false,true]:
			tap(point(controls.get_node("AutoActions/AutoFill")))
			if not await answer(yes,action):return false
			if not yes:ck(_save_hash()==disk and int(world.inventory[item])==before,"cancel "+mode)
		ck(int(world.inventory[item])==before-3 and world.gold==funds+int(preview.payment),"single charge "+mode)
		h._close_workspace()
		await process_frame
		reload_inventory()
		ck(int(world.inventory[item])==before-3 and world.gold==funds+int(preview.payment),"reload "+mode)
		if not sale:ck(world.warehouse.stacks.get(item,0)==kept+3,"deposited only selected")
	return true

func reservation()->bool:
	h.open_inventory_automation_settings("deposit")
	for i in 5:await process_frame
	var view=h.transaction_view
	# No eligible portal on the fixture map. Stage only the selection, leave
	# the real contract rejection in place and never schedule an actual walk.
	view.local_portals=[{"id":"missing-test-target"}]
	view.portal_choice.clear()
	view.portal_choice.add_item("검증")
	view.portal_choice.select(0)
	view.store.button_pressed=true
	var disk=_save_hash()
	for yes in [false,true]:
		view._arm()
		if not await answer(yes,"예약하고 걷기"):return false
		ck(_save_hash()==disk,"cancel and invalid portal keep file")
	var seen=[]
	view._confirm("자동 보관 내역","확인 항목\n".repeat(27),"모두 맡기기",func(n:int):seen.append(n))
	if not ck(modal() is Review and modal()._pages.size()>2,"multi-page review"):return false
	tap(point(modal().confirm_button))
	await process_frame
	ck(seen.is_empty() and modal()!=null,"next page does not accept")
	tap(point(modal().cancel_button))
	await process_frame
	return ck(seen.is_empty() and modal()==null,"cancel from middle")

func category_review()->bool:
	# Use one real catalog candidate in the disposable profile only.
	var auto=world.inventory_automation
	var name_:String=""
	const CAT=preload("res://scripts/warehouse/equipment_category_selection.gd")
	var shop=world.source_shop
	var kind=""
	var rank=""
	var code=0
	for id:int in shop._buy_rows:
		var native:Dictionary=shop._native_supply_binding(id,1)
		if not native.get("native_equipment",false):continue
		var record=native.record
		var key_name:String=native.name
		kind=str(world._equipment_slot_base(record))
		rank=str(record.get("grade",""))
		if not CAT.SLOTS.has(kind) or rank not in CAT.GRADES or int(world.inventory.get(key_name,0))>0:continue
		if auto.equipment_categories._marked(key_name,record,{}) or str(world._enhancement_kind_for_record(record)).is_empty():continue
		# This legacy category owner requires a by-name catalog row. Fresh
		# 523 does not populate that secondary index with native equipment.
		# Stage that condition only in this profile with the identical record.
		if world.loot_catalog.by_name.has(key_name):continue
		world.loot_catalog.by_name[key_name]=record
		var quote=auto.sale_quote(key_name,1,"probe",{key_name:1},{"probe":{"name":key_name,"level":0,"record":record}},0,false)
		if quote.get("ok",false):
			code=id
			name_=key_name
			break
		world.loot_catalog.by_name.erase(key_name)
	if not ck(code>0,"catalog equipment "+str(shop._buy_rows.size())):return false
	if not _issue(code,1):return false
	print("AUTO_TEST_CANDIDATE ",code," ",kind," ",rank)
	h.open_equipment_category_settings(45011)
	for i in 5:await process_frame
	var view=h.transaction_view
	view.grade.select(CAT.GRADES.find(rank))
	view.grade.item_selected.emit(view.grade.selected)
	var idx=view.slot_keys.find(kind)+1
	view.slot.select(idx)
	view.slot.item_selected.emit(idx)
	view.enabled.button_pressed=true
	view.permit_custom.button_pressed=true
	for i in 4:await process_frame
	var specific=""
	for id in view.candidate_buttons:
		if world.item_instances[id].name==name_ and not view.candidate_buttons[id].disabled:
			specific=str(id)
			view.candidate_buttons[id].button_pressed=true
			break
	if not ck(specific!="","held candidate "+str(view.candidates).left(450)):return false
	var disk=_save_hash()
	var funds=world.gold
	for sale in [true,false]:
		var button=view.find_child("EquipmentCategoryCart" if sale else "EquipmentCategoryActivate",true,false)
		view.scroll.ensure_control_visible(button)
		for i in 4:await process_frame
		tap(point(button))
		if not await answer(not sale,"모두 팔기" if sale else "선택 ID·조건 저장"):return false
		if sale:ck(_save_hash()==disk,"cancel item sale")
	h._close_workspace()
	await process_frame
	reload_inventory()
	return ck(world.gold==funds and world.inventory[name_]==1 and auto.contains("sell",name_,specific),"only exact target saved")
