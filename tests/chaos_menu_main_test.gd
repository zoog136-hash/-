extends "res://tests/clan_original_touch_main_test.gd"
## Fresh profile only. Enter through the original menu.
func run() -> void:
	if FileAccess.file_exists("user://twilight_v20_save.json") or OS.get_environment("XDG_DATA_HOME").is_empty():
		quit(2)
		return
	root.size=Vector2i(2408,1080)
	world=load("res://Main.tscn").instantiate()
	root.add_child(world)
	current_scene=world
	world.set_process(false)
	world.save_timer=-100000
	hud=world.hud
	if check(QA.enter_game(world),"enter"):
		await frames()
		world.field_population.set_process(false)
		world.player.set_physics_process(false)
		world.player.auto_enabled=false
		world._clear_monsters()
		await QA.wait_for_aden_source(self,world)
		await frames(8)
		controller=hud.original_main_ui_controller
		if check(is_instance_valid(controller),"installed original UI"):
			await exercise()
	print("CHAOS_MENU_RESULT ",JSON.stringify({"checks":checks,"failures":failures}))
	world.queue_free()
	await frames()
	quit(0 if failures.is_empty() else 1)

const CHAOS=preload("res://scripts/ui/original_ui/source_chaos_catalog.gd")
const INV=preload("res://scripts/loot/patch523_item_inventory.gd")

func touch_at(page: Node2D, at: Vector2, delta: Vector2=Vector2.ZERO) -> void:
	var transform:=page.get_global_transform_with_canvas()
	var event:=InputEventScreenTouch.new()
	event.pressed=true
	event.position=transform*at
	root.push_input(event,true)
	await process_frame
	if not delta.is_zero_approx():
		var drag:=InputEventScreenDrag.new()
		drag.position=transform*(at+delta)
		drag.relative=drag.position-event.position
		root.push_input(drag,true)
		await process_frame
	event=InputEventScreenTouch.new()
	event.position=transform*(at+delta)
	root.push_input(event,true)
	await frames(4)

func exercise() -> void:
	check(CHAOS.read_records("user://missing_chaos.json").is_empty(),"missing entry fails closed")
	var selection:=OS.get_environment("TWILIGHT_SOURCE523_UI_ICONS")
	OS.set_environment("TWILIGHT_SOURCE523_UI_ICONS","")
	var opened: bool=await menu("refine523")
	OS.set_environment("TWILIGHT_SOURCE523_UI_ICONS",selection)
	if not check(opened and controller.refine_window_is_open() and controller.refine_window().chaos==null,"absent supplemental scenes keep order"):return
	hud._close_workspace()
	await frames()
	var granted: Array=[]
	for id: int in [681,601,326]:granted.append({"item_class_id":id,"amount":1,"bless_raw":1,"enchant":3})
	if not check(INV.commit(world,granted,{"kind":"qa_chaos_materials"}),"physical items"):return
	var save_hash:=FileAccess.get_sha256(world.save_path())
	var coins: int=world.gold
	var physical: Dictionary=world.item_instances.duplicate(true)
	if not await menu("refine523"):return
	var window: RefCounted=controller.refine_window()
	if not check(window!=null and window.chaos!=null,"original choice from menu"):return
	var c: RefCounted=window.chaos
	await touch_at(c.scene,Vector2(-470,0))
	check(not window.is_open(),"outside touch on choice closes")
	if not await menu("refine523"):return
	c=window.chaos
	if not await press("_choose_chaos"):return
	if not check(c.member==CHAOS.ROOT,"chaos page"):return
	check(not c.scene.source_nodes[4708].is_visible_in_tree() and c.scene.source_nodes[4136].is_visible_in_tree(),"no quote or sample amount")
	check(c.scene.source_nodes[2312].is_visible_in_tree() and CHAOS.NOTICE in "".join(c.scene.source_nodes[2312].get_meta("source_text").source_lines),"notice before inspecting material")
	await touch_at(c.scene,c.scene.to_local(c.scene.source_nodes[4136].global_position))
	check(is_instance_valid(c.scene) and c.member==CHAOS.ROOT and save_hash==FileAccess.get_sha256(world.save_path()) and world.gold==coins and physical==world.item_instances,"disabled button cannot spend")
	await touch_at(c.scene,Vector2(0,240))
	check(c._items.size()==2 and c.inventory_pictures==2,"only Base members in physical bag")
	await press("_inspect",str(c._items[0].uid))
	check(c._selected==[c._items[0].uid] and c._quote.is_empty(),"one item registered, no quote")
	# The original 연금 재료 panel: its tabs, its count and its four help pages.
	check(c._items.size()==2 and await press("_set_tab","etc") and c._tab=="etc" and c.inventory_pictures==0,"기타 lists no equipment")
	check(await press("_set_tab","equip") and c.inventory_pictures==2,"장비 lists them again")
	check(await press("_set_tab","all") and c._selected.size()==1,"the registered material stays through the tabs")
	if await press("_help"):
		check(c._help_box.is_open() and c._help_box.page_count()==4,"the original four help pages")
		await press("step","[1]")
		check(c._help_box.page()==1,"next page")
		await touch_at(c._help_box._scene,Vector2(0,280)) # outside the page band
		check(not c._help_box.is_open() and c.member==CHAOS.ROOT,"closed back to the page")
	if not await press("_catalog"):return
	if not check(is_instance_valid(c.popup),"original material list"):return
	check(c._groups[0].size()==390 and not c._groups[0].has(583) and c._rows.size()==28 and c.pictures==28,"Base rows only, visible icons only")
	for grade: int in [2,3,4,0]:
		await press("_display",str(grade))
		check(c._grade==grade and c._line==0 and c.pictures==28,"grade filter resets visible page")
	var seen: Dictionary={}
	for page: int in range(14):
		for id: int in c._rows:seen[id]=true
		check(c.pictures==c._rows.size(),"pictures on page %d" % page)
		if page<13:await touch_at(c.scene,Vector2(100,165),Vector2(0,-300))
	check(CHAOS.D.row("ItemClass",583).get("TestItem")==true,"391 Base rows include one excluded test boot")
	check(seen.size()==390 and not seen.has(583) and c._line==52,"vertical swipes reach all Base items")
	await press("_identify",str(c._rows[0]))
	var name: String=CHAOS.Identity.original_name(c._rows[0])
	check(not name.is_empty() and name in str(c.popup.source_nodes[4060].get_meta("source_text").source_lines),"touched name")
	await press("dismiss")
	if not check(not is_instance_valid(c.popup),"dismissed"):return
	await press("_close_requested")
	if not check(not controller.refine_window_is_open(),"close"):return
	if not await menu("refine523"):return
	if not await press("_choose_order"):return
	check(window.chaos==null and window.is_open(),"order")
	hud._close_workspace()
	await frames()
	check(save_hash==FileAccess.get_sha256(world.save_path()) and world.gold==coins and world.item_instances==physical,"no spend or save")
	hud.open_bless_refine523()
	await frames()
	check(window.is_open() and window.chaos==null,"direct order shortcut skips choice")
	hud._close_workspace()
	await frames()
	world._load_game(true)
	await frames()
	check(world.gold==coins and world.item_instances.size()==physical.size(),"reload preserves items and funds")
	if not await menu("refine523"):return
	if not await press("_choose_chaos"):return
	check(window.chaos!=null and window.chaos.inventory_pictures==2,"reopen after reload")

	await press("_close_requested")
	if not check(not window.is_open(),"closed to change equipment"):return
	var protected_refs: Dictionary={}
	for key: String in world.item_instances:
		var physical_item: Dictionary=world.item_instances[key]
		var source_id:=int(physical_item.get("record",{}).get("source_item_class_id",0))
		if source_id in [601,681]:protected_refs[source_id]=physical_item.name+"@@@"+key
	if not check(protected_refs.size()==2,"two identified materials"):return
	world._set_item_locked(protected_refs[601],true)
	world._equip_reference_in_slot(protected_refs[681],"belt")
	if not check(world.equipped_items.belt.get("instance_id")==protected_refs[681].get_slice("@@@",1),"belt worn"):return
	if not check(world._save_game(true)==OK,"save lock and equipment"):return
	world._load_game(true)
	await frames(6)
	var protected_save:=FileAccess.get_sha256(world.save_path())
	if not await menu("refine523"):return
	if not await press("_choose_chaos"):return
	c=window.chaos
	check(c.inventory_pictures==0 and c._items.is_empty(),"worn and locked excluded after reload")
	await press("_catalog")
	check(c._groups[0].has(601) and c._groups[0].has(681),"reference catalog remains complete")
	await press("dismiss")
	await press("_close_requested")
	check(protected_save==FileAccess.get_sha256(world.save_path()),"browsing does not save")
	world._set_item_locked(protected_refs[601],false)
	await frames()
	if not await menu("refine523"):return
	if not await press("_choose_chaos"):return
	c=window.chaos
	check(c.inventory_pictures==1 and c._items.size()==1 and c._items[0].id==601,"unlocked physical record returns alone")
	await press("_close_requested")
