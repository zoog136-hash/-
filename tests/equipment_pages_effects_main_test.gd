extends "res://tests/character_equipped_tap_detail_main_test.gd"
const SUPPLY=preload("res://scripts/loot/patch523_item_inventory.gd")
const Tip=preload("res://scripts/ui/original_ui/source_main_item_tooltip.gd")

func swipe(at: Vector2, by: Vector2) -> void:
	touch(at,true)
	await process_frame
	for i in range(1,5):
		var drag:=InputEventScreenDrag.new()
		drag.index=0
		drag.relative=by/4.0
		drag.position=at+by*float(i)/4.0
		root.push_input(drag,true)
		await process_frame
	touch(at+by,false)
	await frames(5)

func exercise(controller: Node) -> void:
	var staged:=SUPPLY.stage(w,[{"item_class_id":326,"amount":1,"bless_raw":2,"enchant":3}],
		{"kind":"twilight_debug_catalog","initial_level_origin":"twilight_debug_default_zero","controls_test_origin":"equipment pages"})
	if not check(staged.get("ok",false),"issue real weapon "+str(staged.get("reason",""))):return
	w.inventory=staged.overrides.inventory
	w.item_instances=staged.overrides.item_instances
	var uid: String=""
	for key: String in w.item_instances:
		if int(w.item_instances[key].get("record",{}).get("source_item_class_id",0))==326:uid=key
	if not check(not uid.is_empty(),"physical weapon"):return
	var physical: Dictionary=w.item_instances[uid]
	var reference: String=physical.name+"@@@"+uid
	w._equip_reference_in_slot(reference,"weapon")
	w._publish_player_hud(false)
	hud.refresh_inventory(w.inventory)
	await frames(5)
	if not check(w.equipped_items.get("weapon",{}).get("instance_id")==uid,"weapon worn"):return
	var prepared: Dictionary=w._physical_enhancement_record({"instance_id":uid})
	var bonus: Dictionary=w.EQUIPMENT_BLESSING.bonus_for("", "weapon",prepared)
	var stats: Dictionary=w.ENCHANT.stat_values("weapon",int(physical.level),prepared)
	print("GEAR_STATUS ",[physical.level,w.patch523_equipment.bless_code(physical),bonus,stats])
	if not check(w._save_game(true)==OK,"save worn instance"):return
	await tap(center(controller._char_scene.source_nodes[20060].get_meta("source_button")._input_area))
	await frames(8)
	if not check(controller.character_is_open(),"HUD level to original equipment"):return
	var view=controller._character_view
	for index in [1,2,0]:
		var btn=button_for(view.presentation().scene,"_equipment_set_requested",[index])
		if not check(is_instance_valid(btn),"set control "+str(index)):return
		await tap(center(btn))
		check(w.equipment_set_active()==index and view.equipment_set_shown()==index,"SET "+str(index+1))
	var slot=button_for(view.presentation().scene,"activate",["weapon"])
	if not check(is_instance_valid(slot),"weapon button"):return
	var point: Vector2=center(slot)
	await swipe(point,Vector2(-144,0))
	check(view._page_index==1 and not controller.item_tooltip_is_open(),"slot drag to B does not inspect")
	if controller.item_tooltip_is_open():controller.close_item_tooltip()
	await swipe(center(view._page_view.input_control()),Vector2(144,0))
	check(view._page_index==0 and not controller.item_tooltip_is_open(),"page A return")
	await tap(point)
	if not check(controller.item_tooltip_is_open(),"tap original equipped slot"):return
	var tip=controller.item_tooltip()
	var rows: Array=tip.last_result.rows
	print("GEAR_TIP ",rows)
	check(tip.reference==reference,"selected physical item")
	check(not bonus.is_empty() and not stats.is_empty(),"source enchant and blessing present")
	for line in Tip.accessory_rows(bonus):
		check(rows.has(["축복 "+str(line[0]),line[1]]),"actual blessing "+str(line))
	for line in Tip.accessory_rows(stats):
		check(rows.has(["강화 "+str(line[0]),line[1]]),"actual rank "+str(line))
	check(tip.last_result.extra_rows==rows.size()-1,"all lines mounted")
	await tap(center(tooltip_button("Btn_Close")))
	check(not controller.item_tooltip_is_open() and controller.character_is_open(),"dismiss without unequip")
	check(w.equipped_items.get("weapon",{}).get("instance_id")==uid,"physical instance retained")
	await swipe(point,Vector2(0,100))
	check(view._page_index==0 and not controller.item_tooltip_is_open(),"vertical drag is not a page or slot tap")
	if not check(w._save_game(true)==OK,"save after page changes"):return
	hud._close_workspace()
	var previous=w.item_instances
	w._load_game(true)
	check(not is_same(previous,w.item_instances) and not w.source_save_blocked,"real reload")
	check(w.item_instances.get(uid,{}).get("level")==3 and w.equipped_items.get("weapon",{}).get("instance_id")==uid,"same worn rank on reload")
	check(w._equipped_bless_bonus("hp")==int(bonus.get("hp",-1)),"shown blessing agrees with reloaded gameplay")

func run() -> void:
	if FileAccess.file_exists("user://twilight_v20_save.json") or OS.get_environment("XDG_DATA_HOME").is_empty():
		quit(2)
		return
	root.size=Vector2i(2408,1080)
	w=load("res://Main.tscn").instantiate()
	root.add_child(w)
	current_scene=w
	w.set_process(false)
	w.save_timer=-100000
	if check(QA.enter_game(w,"기사"),"Main"):
		hud=w.hud
		w.field_population.set_process(false)
		w.player.set_physics_process(false)
		w.level=85
		await QA.wait_for_aden_source(self,w)
		await frames(10)
		if check(is_instance_valid(hud.original_main_ui_controller),"original HUD"):
			await exercise(hud.original_main_ui_controller)
	w.queue_free()
	await frames(4)
	print("EQUIPMENT_PAGES_RESULT ",JSON.stringify({"checks":checks,"failures":failures}))
	quit(0 if failures.is_empty() and checks>10 else 1)
