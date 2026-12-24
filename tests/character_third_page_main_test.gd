extends "res://tests/equipment_pages_effects_main_test.gd"
const MORE=preload("res://scripts/ui/original_ui/source_character_extra_page.gd")

func exercise(controller: Node) -> void:
	var requests: Array=[]
	for item in [882,289062,213481,30671,121543,632]:
		requests.append({"item_class_id":item,"amount":1,"bless_raw":1,"enchant":0})
	var staged:=SUPPLY.stage(w,requests,
		{"kind":"twilight_debug_catalog","initial_level_origin":"twilight_debug_default_zero","controls_test_origin":"equipment pages"})
	if not check(staged.get("ok",false),"issue source material "+str(staged.get("reason",""))):return
	w.inventory=staged.overrides.inventory
	w.item_instances=staged.overrides.item_instances
	var refs: Dictionary={}
	var slots: Dictionary={882:"rune",289062:"catalyst",213481:"crystal",30671:"seal1",121543:"relic_item",632:"earring1"}
	for key: String in w.item_instances:
		var physical: Dictionary=w.item_instances[key]
		var id:=int(physical.get("record",{}).get("source_item_class_id",0))
		if slots.has(id):
			refs[slots[id]]=physical.name+"@@@"+key
			w._equip_reference_in_slot(refs[slots[id]],slots[id])
	w._publish_player_hud(false)
	hud.refresh_inventory(w.inventory)
	await frames(6)
	await tap(center(controller._char_scene.source_nodes[20060].get_meta("source_button")._input_area))
	await frames(8)
	if not check(controller.character_is_open(),"HUD level to equipment"):return
	var view=controller._character_view
	if not check(refs.size()==slots.size(),"six distinct equipment records"):return
	for s: String in refs:check(w.equipped_items[s].get("instance_id")==refs[s].get_slice("@@@",1),"physical item "+s)
	if not check(w._save_game(true)==OK,"save equipped records"):return
	var before: String=FileAccess.get_sha256(w.save_path())
	var at: Vector2=center(view._page_view.input_control())
	await swipe(at,Vector2(-144,0))
	check(view._page_index==1,"second page")
	var ear: Control=button_for(view.presentation().scene,"activate",["earring1"])
	if check(is_instance_valid(ear),"original earring button on B"):
		await tap(center(ear))
		check(controller.item_tooltip_is_open() and str(controller.item_tooltip().get("reference"))==refs.earring1,"same earring")
		controller.close_item_tooltip()
		await frames(4)
	await swipe(at,Vector2(-144,0))
	if not check(view._page_index==2,"third page"):return
	var page: Node2D=view._page_view._pages[2].renderer
	check(page.source_member==MORE.MEMBER and page.source_nodes[16368].is_visible_in_tree(),"C original background")
	check(not page.source_nodes[6508].visible,"second rune remains unavailable before unlock")
	check(not view._page_view._pages[1].renderer.source_nodes[39144].visible,"no duplicate B rune")
	for k: String in refs:
		if k=="earring1":continue
		var live: Dictionary=view._live_slots[k]
		check(live.page==page and live.slot.source_nodes[15012].is_visible_in_tree(),"original icon on C "+k)
		var slot: Control=button_for(view.presentation().scene,"activate",[k])
		if not check(is_instance_valid(slot),"equipped on C "+k):continue
		await tap(center(slot))
		check(controller.item_tooltip_is_open() and str(controller.item_tooltip().get("reference"))==refs[k],"same detail "+k)
		controller.close_item_tooltip()
		await frames(4)
	await swipe(at,Vector2(-144,0))
	check(view._page_index==3 and view._page_view._pages[3].renderer.source_member=="UI/FloatingUi/CharacterInfo_EquipSlotSet_D.csb","the original card page follows C")
	for index: int in [2,1,0]:
		await swipe(at,Vector2(144,0))
		check(view._page_index==index,"reverse swipe "+str(index))
	hud._close_workspace()
	await frames(4)
	check(FileAccess.get_sha256(w.save_path())==before,"page navigation and inspection never save")
	w._load_game(true)
	await frames(6)
	await tap(center(controller._char_scene.source_nodes[20060].get_meta("source_button")._input_area))
	await frames(6)
	if not check(controller.character_is_open(),"equipment reopened after reload"):return
	for index: int in [1,2]:
		await swipe(center(view._page_view.input_control()),Vector2(-144,0))
		check(view._page_index==index,"page after reload "+str(index))
	for k: String in refs:check(w.equipped_items[k].get("instance_id")==refs[k].get_slice("@@@",1),"same ownership "+k)
	hud._close_workspace()
	await frames(4)
	var path:=OS.get_environment("TWILIGHT_SOURCE523_UI_ICONS")
	OS.set_environment("TWILIGHT_SOURCE523_UI_ICONS","")
	await tap(center(controller._char_scene.source_nodes[20060].get_meta("source_button")._input_area))
	await frames(6)
	OS.set_environment("TWILIGHT_SOURCE523_UI_ICONS",path)
	if not check(controller.character_is_open() and view._page_view._pages.size()==2,"missing supplemental index keeps A/B"):return
	check(view._page_index==1 and view._page_view._pages[1].renderer.source_nodes[39144].is_visible_in_tree(),"rune returns to B in fallback")
