extends "res://tests/equipment_pages_effects_main_test.gd"
## Isolated Main with original 523 items and UI52. Only the fixture grants and
## equips records directly. Navigation and inspection use the original buttons.
# Earrings use different 523 EquipGroupID sets so both can be worn.
const WORN = [
	{601:"gaiters",140671:"shoulder",183681:"badge"},
	{632:"earring1",226892:"earring2",681:"belt",394:"necklace",651:"ring1",652:"ring2",653:"ring3",654:"ring4",149343:"bracelet",315942:"bracelet2",158761:"bracelet_bm"},
	{30671:"seal1",130551:"seal2",882:"rune",289062:"catalyst",213481:"crystal",121543:"relic_item"}
]

func exercise(controller: Node) -> void:
	var requests: Array=[]
	var slots: Dictionary={}
	for page: Dictionary in WORN:
		for source_id: int in page:
			requests.append({"item_class_id":source_id,"amount":1,"bless_raw":1,"enchant":0})
			slots[source_id]=page[source_id]
	var staged:=SUPPLY.stage(w,requests,{"kind":"twilight_debug_catalog","initial_level_origin":"twilight_debug_default_zero","controls_test_origin":"equipment pages"})
	if not check(staged.get("ok",false),"issue original items "+str(staged.get("error",""))):return
	w.inventory=staged.overrides.inventory
	w.item_instances=staged.overrides.item_instances
	var refs: Dictionary={}
	for key: String in w.item_instances:
		var physical: Dictionary=w.item_instances[key]
		var id:=int(physical.get("record",{}).get("source_item_class_id",0))
		if not slots.has(id):continue
		var slot: String=slots[id]
		var ref: String=physical.name+"@@@"+key
		w._equip_reference_in_slot(ref,slot)
		if check(w.equipped_items.get(slot,{}).get("instance_id")==key,"worn "+slot+" "+str(id)):refs[slot]=ref
	# Every slot's own +N: 1, 2, 3 ... in the order worn.
	var ranks: Dictionary={}
	for slot: String in refs:
		ranks[slot]=ranks.size()+1 if slot!="catalyst" else 0
		w.item_instances[refs[slot].get_slice("@@@",1)]["level"]=ranks[slot]
	w.mark_ownership_changed()
	w._publish_player_hud(false)
	hud.refresh_inventory(w.inventory)
	await frames(6)
	if not check(w._save_game(true)==OK,"save worn items"):return
	var before:=FileAccess.get_sha256(w.save_path())
	await tap(center(controller._char_scene.source_nodes[20060].get_meta("source_button")._input_area))
	await frames(8)
	if not check(controller.character_is_open(),"HUD level to equipment"):return
	var view=controller._character_view
	for index: int in WORN.size():
		if index>0:await swipe(center(view._page_view.input_control()),Vector2(-144,0))
		if not check(view._page_index==index,"equipment page "+str(index)):return
		check(lit_dots(view)==[index] and view._dots.size()==4,"page dot %d of 4 is lit: %s" % [index,str(lit_dots(view))])
		for argument: String in args():
			if argument.begins_with("--shots=") and DisplayServer.get_name()!="headless":
				await frames(20)
				await RenderingServer.frame_post_draw
				root.get_texture().get_image().save_png(argument.trim_prefix("--shots=").path_join("equip%d.png" % index))
		for slot: String in WORN[index].values():
			if not refs.has(slot):continue
			var control:=button_for(view.presentation().scene,"activate",[slot])
			if not check(is_instance_valid(control),"mapped "+slot):continue
			var live: Dictionary=view._live_slots[slot]
			check(live.page==view._page_view._pages[index].renderer and live.slot.source_nodes[15012].is_visible_in_tree(),"icon "+slot)
			var number: Node2D=live.slot.source_nodes[6880]
			check(number.is_visible_in_tree()==(ranks[slot]>0) and (ranks[slot]==0 or number.get_meta("source_text").original_options.text=="+%d" % ranks[slot]),"%s shows its +%d" % [slot,ranks[slot]])
			await tap(center(control))
			check(controller.item_tooltip_is_open() and str(controller.item_tooltip().get("reference"))==refs[slot],"detail "+slot)
			if controller.item_tooltip_is_open():
				await tap(center(tooltip_button("Btn_Close")))
				check(not controller.item_tooltip_is_open() and controller.character_is_open(),"close "+slot)
	for index: int in 3:
		var set_button: Node=view._scene.project_player([view.PROJECT,view.EQUIP_PROJECT]).player.source_nodes[view.EQUIP_SETS[index][0]].get_meta("source_button")
		check(set_button.current_state=="normal","%dSET is drawn as a usable button" % (index+1))
		if index==0:
			await tap(center(set_button._input_area))
			check(hud.message_label.text=="현재 장비 세트와 동일한 상태입니다.","the worn set says so: "+hud.message_label.text)
	hud._close_workspace()
	await frames(4)
	check(FileAccess.get_sha256(w.save_path())==before,"inspection does not save")
	w._load_game(true)
	await frames(6)
	for slot: String in refs:check(w.equipped_items.get(slot,{}).get("instance_id")==refs[slot].get_slice("@@@",1),"restore "+slot)

func lit_dots(view: RefCounted) -> Array:
	var lit: Array=[]
	for index: int in view._dots.size():
		if view._dots[index].source_nodes[view.DOT_ON].is_visible_in_tree():lit.append(index)
	return lit
