extends "res://tests/bag_box_quantity_main_test.gd"
func installed() -> void:
	world.field_population.set_process(false)
	world.player.set_physics_process(false)
	world._clear_monsters()
	world.level=90
	DROP.rotate_ended_dates=true
	const BOX_ID:=135653
	const SWORD_ID:=438
	if not _issue(BOX_ID,3) or not await open_bag_button(): return
	for frame in 5:await process_frame
	var n: int=world.hud.system_loot.size()
	for button: String in ["Btn_Cancel","Btn_Select"]:
		await _bag_action(BOX_ID)
		var popup: RefCounted=_controller().drop_confirm_popup()
		if not ck(popup!=null and popup.is_open(),"real keypad"):return
		await key(popup,"Btn_No_2")
		await key(popup,button)
		for frame in 5:await process_frame
		if button=="Btn_Cancel":ck(_amount(BOX_ID)==3 and _amount(SWORD_ID)==0 and n==world.hud.system_loot.size(),"cancel unchanged")
	if not ck(_amount(BOX_ID)==1 and _amount(SWORD_ID)>0 and n+1==world.hud.system_loot.size(),"committed once"):return
	var loot:Dictionary=world.hud.system_loot.back()
	ck(loot.id==SWORD_ID and loot.amount==2 and loot.amount==_amount(SWORD_ID),"correct amount")
	ck(loot.text==world.hud.message_label.text and loot.text.contains("+11 축복받은 커츠의 검"),"matches the original grant text")
	reload_inventory()
	for frame in 5:await process_frame
	ck(_amount(BOX_ID)==1 and _amount(SWORD_ID)==loot.amount and world.hud.system_loot.is_empty(),"reload")
	completed_choices=true
	completed_normal=true
	return
