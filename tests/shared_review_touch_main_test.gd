extends "res://tests/field_ui52_main_test.gd"
## Installed original pack and disposable profile only. Explicitly mount the
## secondary panels to isolate their action from the preferred native route.
const Review=preload("res://scripts/ui/original_ui/source_main_awakening_review.gd")
var w
var h
func run()->void:
	if FileAccess.file_exists("user://twilight_v20_save.json") or OS.get_environment("XDG_DATA_HOME").is_empty():
		quit(2)
		return
	root.size=Vector2i(2048,919)
	w=load("res://Main.tscn").instantiate()
	root.add_child(w)
	current_scene=w
	w.set_process(false)
	w.save_timer=-100000
	if check(QA.enter_game(w),"Main"):
		w.player.set_physics_process(false)
		w.field_population.set_process(false)
		w._clear_monsters()
		await QA.wait_for_aden_source(self,w)
		h=w.hud
		await frames()
		await panels()
	print("FIXED_REVIEW_RESULT ",JSON.stringify({"checks":checks,"failures":failures}))
	w.queue_free()
	await frames(3)
	quit(0 if failures.is_empty() else 1)

func box():
	return h.get_node_or_null("Root/TwilightConfirmation")

func press(b:Control,label:String)->bool:
	if not check(is_instance_valid(b) and b.is_visible_in_tree() and not b.disabled and root.get_visible_rect().has_point(center(b)),label+" button"):return false
	await tap(center(b))
	return true

func review(b:Control,id:String,accept:bool=false)->bool:
	if not await press(b,id):return false
	var modal=box()
	if not check(modal is Review,id+" native"):return false
	check(modal._scene.source_member=="UI/CommonUi/Common_MessageBox.csb" and not modal._pages.is_empty(),id+" original scene")
	if not accept:
		await tap(center(modal.cancel_button))
	else:
		for i in modal._pages.size():
			await tap(center(modal.confirm_button))
	return check(box()==null,id+" closed")

func panels()->void:
	w.inventory["다이아"]=5000
	var service=w.death_recovery
	var offer=service.quote_slot("exp")
	check(offer.ok,"original slot offer")
	h._open_window("death523","사망 복구","")
	var d=preload("res://scripts/death/recovery_ui.gd").new()
	h.workspace.mount(d)
	d.configure(service)
	await frames()
	var before=service.slot_capacity("exp")
	if offer.ok and await review(d.find_child("Death523Slot_exp",true,false),"M44"):
		check(w.inventory["다이아"]==5000 and service.slot_capacity("exp")==before,"cancel fee")
		if await review(d.find_child("Death523Slot_exp",true,false),"M44",true):
			check(w.inventory["다이아"]==5000-offer.cost and service.slot_capacity("exp")==before+offer.amount,"pay once")
			w._load_game(true)
			await frames()
			check(w.inventory["다이아"]==5000-offer.cost and service.slot_capacity("exp")==before+offer.amount,"reload")
	h._close_workspace()
	await frames()
	# The secondary buyer accepts loose stock only. New characters can
	# have exclusively receipted starter stacks on the installed pack.
	var loose: String=""
	for item: String in w.inventory:
		if int(w._find_catalog_item_record(item).get("source_item_class_id",0))==385:
			loose=item
			break
	if not check(not loose.is_empty(),"catalog mana potion for loose sale"):return
	w.inventory[loose]+=1
	for id in ["S42","S40"]:
		h._open_window("warehouse" if id=="S42" else "sell",id,"")
		var view=preload("res://scripts/ui/renewal_warehouse.gd").new() if id=="S42" else preload("res://scripts/ui/renewal_sell.gd").new()
		h.workspace.mount(view)
		view.configure(h)
		await frames()
		for index in view.entries.size():
			if id=="S40" and view.entries[index].name!=loose:continue
			view.listing.select(index)
			view.listing.item_selected.emit(index)
			if not view.action.disabled:break
		await frames()
		var bag=w.inventory.duplicate(true)
		var money=w.gold
		if await review(view.action,id):check(w.inventory==bag and w.gold==money,"cancel "+id)
		h._close_workspace()
		await frames()
	var commits=[]
	Review.request(h,"확인","상세 설명\n".repeat(18),"확인",func(n):commits.append(n))
	await frames()
	var popup=box()
	if check(popup is Review and popup._pages.size()>1,"multi page"):
		Review.request(h,"중복","중복","확인",func(n):commits.append(2))
		for page in popup._pages.size():
			check(commits.is_empty(),"before last")
			await tap(center(popup.confirm_button))
		check(commits==[1],"single commit")
	h.confirm_action("수량","수량","확인",func(n):commits.append(n),3)
	await frames()
	check(box()!=null and box().quantity.max_value==3,"quantity preserved")
	if box()!=null:box().dismiss()
