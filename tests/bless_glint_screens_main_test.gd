extends "res://tests/character_equipped_tap_detail_main_test.gd"
## User report (phone 523.2064): "there is no blessing glitter in the character
## info window" and "after blessing or crafting accessories there is no glitter".
## Actual Main with the original 523 pack, driving the real screens:
## - an accessory is worn through the bag's activation, 캐릭터 정보 is open, and
##   the original 축복 부여 주문서 blesses that worn accessory: its slot must
##   start the original Fx_Item_Bless glint, and still have it after a reload;
## - a second copy is blessed while the original bag is open;
## - the original craft 40021 (blessed 스냅퍼의 용사 반지, Grade 42 "특수") is
##   made in the original 제작 window: the 제작 결과 window, the bag and the
##   equipment slot show the glint;
## - a full bag of blessed items: only slots inside the list's view animate,
##   none after they are scrolled out or the window is closed.
## Without the pack the check reports SKIPPED. With a display and
## --bless-shots=<absolute dir> it also saves pictures (never committed);
## --android-blend measures with the UI blends the phone draws, and only those:
## pictures meant to look like the phone need --phone-drawing (support/phone_drawing.gd).
const FX=preload("res://scripts/ui/original_ui/source_item_bless_fx.gd")
const INV=preload("res://scripts/loot/patch523_item_inventory.gd")
const PRESENCE=preload("res://tests/pack_presence.gd")
const Equipment=preload("res://scripts/ui/original_ui/source_main_character_equipment_bindings.gd")
const MARK="BLESS_GLINT_SCREENS_RESULT"
const ORIGIN={"kind":"twilight_debug_catalog","initial_level_origin":"twilight_debug_default_zero"}
const RING=308        # 기사단의 반지 (각인), Grade 3
const SCROLL=65291    # 축복 부여 주문서 (각인)
const SNAPPER=2421    # 스냅퍼의 용사 반지, Grade 42 (특수)
const HELMET=256      # 마법 방어 투구, Grade 1
const CRAFT="patch523:40021"  # +1 스냅퍼의 용사 반지 x2 -> blessed 스냅퍼의 용사 반지
var controller: Node
var ran: bool=false

func grant(rows: Array) -> bool:
	var grants: Array=[]
	for row: Array in rows:grants.append({"item_class_id":row[0],"amount":row[1],"bless_raw":row[2],"enchant":row[3]})
	var before: Dictionary=w.item_instances.duplicate()
	var ok: bool=INV.commit(w,grants,ORIGIN)
	added=[]
	for id: String in w.item_instances:
		if not before.has(id):added.append(id)
	w._update_hud();hud.refresh_inventory(w.inventory)
	await frames(3)
	return ok
var added: Array[String]=[]

func check(ok: bool, label: String) -> bool:
	checks+=1
	if not ok:
		failures.append(label)
		printerr("BLESS_GLINT_SCREENS_FAIL ",label)
	return ok

func reference(id: String) -> String:
	return str(w.item_instances[id].name)+"@@@"+id

func item_class(id: String) -> int:
	return int(w.item_instances[id].get("record",{}).get("source_item_class_id",0))

func fx_of(icon: Variant) -> Node2D:
	return (icon as Node).get_parent().get_node_or_null(FX.NODE_NAME) as Node2D if icon is Node2D else null

func panel_of(icon: Variant) -> String:
	var fx: Node2D=fx_of(icon)
	return str(fx.get_meta("panel","")) if fx!=null and fx.is_visible_in_tree() else ""

## The glint a slot holds, also on a page out of view.
func built_panel(icon: Variant) -> String:
	var fx: Node2D=fx_of(icon)
	return str(fx.get_meta("panel","")) if fx!=null else ""

func worn_slot(id: String) -> String:
	for slot: String in w.equipped_items:
		if str((w.equipped_items[slot] as Dictionary).get("instance_id",""))==id:return slot
	return ""

func char_icon(id: String) -> Variant:
	var live: Dictionary=controller._character_view._live_slots.get(worn_slot(id),{})
	return live.slot.source_nodes[Equipment.ICON] if not live.is_empty() else null

func bag_icon(id: String) -> Variant:
	var view: RefCounted=controller._inventory_view
	var hit: Dictionary=view._hits.get(reference(id),{})
	return hit.native_slot_scene.source_nodes[view.Slots.ICON] if not hit.is_empty() else null

func wear(id: String) -> bool:
	var bag: Control=hud.lineage_inventory_ui
	bag._select_item(reference(id))
	bag._activate_selected()
	await frames(4)
	return not worn_slot(id).is_empty()

func open_character() -> bool:
	hud._close_workspace()
	await frames(3)
	hud.open_character()
	await frames(8)
	return controller.character_is_open()

## Swipes the slot pages (accessories are on the second one) to `id`'s slot.
func swipe_to(id: String) -> bool:
	var view: RefCounted=controller._character_view
	for tries: int in range(4):
		if on_page(id):return true
		var at: Vector2=center(view._page_view.input_control())
		touch(at,true)
		await process_frame
		for i: int in range(1,5):
			var drag:=InputEventScreenDrag.new()
			drag.index=0
			drag.relative=Vector2(-40,0)
			drag.position=at+Vector2(-40.0*i,0)
			root.push_input(drag,true)
			await process_frame
		touch(at+Vector2(-160,0),false)
		await frames(5)
	return on_page(id)

func on_page(id: String) -> bool:
	var view: RefCounted=controller._character_view
	return view._live_slots.get(worn_slot(id),{}).get("page")==view._page_view._pages[view._page_index].renderer

func open_bag() -> bool:
	hud._close_workspace()
	await frames(3)
	if not hud.original_inventory_is_open():hud.toggle_inventory()
	await frames(40)
	return controller.inventory_is_open()

func bless(id: String) -> bool:
	var scroll: String=""
	for uid: String in w.item_instances:
		if item_class(uid)==SCROLL:scroll=reference(uid)
	var ok: bool=w.consumable_service.apply_bless_scroll(scroll,reference(id),0.0)
	await frames(4)
	return ok

func picture(name: String) -> void:
	var dir: String=""
	for arg: String in args():
		if arg.begins_with("--bless-shots="):dir=arg.trim_prefix("--bless-shots=")
	if dir.is_empty() or DisplayServer.get_name()=="headless":return
	await frames(35)
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(dir.path_join(name+".png"))

## Every glint node below `node` that is drawn or stepped.
func running(node: Node) -> int:
	var count: int=0
	for child: Node in node.find_children(FX.NODE_NAME+"*","",true,false):
		if child is Node2D and (child as Node2D).is_visible_in_tree() and child.can_process():count+=1
	return count

func processing(node: Node) -> int:
	var count: int=0
	for child: Node in node.find_children(FX.NODE_NAME+"*","",true,false):
		if child.can_process():count+=1
	return count

func run() -> void:
	snapshot_user("user://")
	# The phone's fixed blends (no destination copy), for the cost figures.
	if "--android-blend" in args():preload("res://scripts/ui/original_ui/source_blend.gd").screen_copy_available=false
	if DisplayServer.get_name()=="headless":root.size=Vector2i(2000,897)
	w=load("res://Main.tscn").instantiate()
	root.add_child(w)
	current_scene=w
	w.save_timer=-100000
	if PRESENCE.definitions() and check(QA.enter_game(w,"기사"),"actual Main map entry"):
		hud=w.hud
		await QA.wait_for_aden_source(self,w)
		w.field_population.set_process(false);w.player.set_physics_process(false)
		w._clear_monsters();w._clear_drops()
		w.level=85
		w.gold=1000000000
		await frames(10)
		controller=hud.get("original_main_ui_controller")
		if check(is_instance_valid(controller) and controller.get("_character_view")!=null and FX.pack()!=null,"the original UI and Fx_Item_Bless are installed"):
			ran=true
			await exercise(controller)
	w.queue_free()
	await frames(4)
	restore_user("user://")
	print(MARK," ",JSON.stringify(PRESENCE.skipped({"checks":checks,"failures":failures,"evidence":evidence},ran,"blessed glint on the original screens")))
	quit(0 if failures.is_empty() else 1)

func exercise(_controller: Node) -> void:
	await blessed_by_scroll()
	await glint_and_new_slot()
	await crafted()
	await secret_craft()
	await full_bag()

func blessed_by_scroll() -> void:
	if not check(await grant([[RING,2,1,0],[SCROLL,5,1,0]]),"issue two plain rings and 축복 부여 주문서"):return
	var rings: Array=added.filter(func(id: String) -> bool:return item_class(id)==RING)
	if not check(rings.size()==2,"two physical rings"):return
	if not check(await wear(rings[0]),"the first ring is worn through the bag"):return
	if not check(await open_character(),"캐릭터 정보 opens"):return
	if not check(await swipe_to(rings[0]),"a swipe shows the ring's slot page"):return
	check(panel_of(char_icon(rings[0]))=="","an unblessed worn ring has no glint")
	await picture("char_ring_plain")
	if not check(await bless(rings[0]),"축복 부여 blesses the worn ring"):return
	check(panel_of(char_icon(rings[0]))=="Panel_Fx_Unique","the open 캐릭터 정보 starts the glint of the worn ring (%s)" % panel_of(char_icon(rings[0])))
	await picture("char_ring_blessed")
	if check(await open_character() and await swipe_to(rings[0]),"캐릭터 정보 opens again"):
		check(panel_of(char_icon(rings[0]))=="Panel_Fx_Unique","a newly opened 캐릭터 정보 shows it (%s)" % panel_of(char_icon(rings[0])))
	if check(await open_bag(),"the original bag opens"):
		check(panel_of(bag_icon(rings[1]))=="","the plain copy has no glint in the bag")
		if check(await bless(rings[1]),"축복 부여 blesses the copy in the bag"):
			await frames(4)
			check(panel_of(bag_icon(rings[1]))=="Panel_Fx_Unique","the open bag starts its glint (%s)" % panel_of(bag_icon(rings[1])))
			await picture("bag_ring_blessed")
	# The same ownership after a save and load.
	check(w._save_game(true)==OK,"save")
	hud._close_workspace()
	await frames(3)
	w._load_game(true)
	await frames(20)
	var stored: Dictionary=w.item_instances.get(rings[0],{})
	evidence["after_load"]={"state":stored.get("bless_state"),"raw":stored.get("record",{}).get("source_bless_raw"),"worn":worn_slot(rings[0])}
	check(w.EQUIPMENT_BLESSING.is_blessed(stored,stored.get("record",{})),"the loaded ring is still blessed")
	if check(await open_character() and await swipe_to(rings[0]),"캐릭터 정보 opens after the load"):
		check(panel_of(char_icon(rings[0]))=="Panel_Fx_Unique","the loaded worn ring glints (%s) %s" % [panel_of(char_icon(rings[0])),str(evidence.after_load)])
	if check(await open_bag(),"the bag opens after the load"):
		check(panel_of(bag_icon(rings[1]))=="Panel_Fx_Unique","the loaded bag ring glints (%s)" % panel_of(bag_icon(rings[1])))
	hud._close_workspace()
	await frames(3)

## One refresh pass that only starts a glint on an earlier slot (the helmet)
## and fills a later empty one (the second ring): the new slot's button works.
func glint_and_new_slot() -> void:
	if not check(await grant([[HELMET,1,1,0],[RING,1,1,0]]),"issue a plain helmet and a ring"):return
	var helmet: String=""
	var ring: String=""
	for id: String in added:
		if item_class(id)==HELMET:helmet=id
		elif item_class(id)==RING:ring=id
	if not check(await wear(helmet),"the helmet is worn: "+str(hud.message_label.text)) or not check(await open_character(),"캐릭터 정보 opens with the helmet"):return
	var view: RefCounted=controller._character_view
	var slots: Array=view._live_slots.keys()
	if not check((w.equipped_items.ring2 as Dictionary).is_empty() and slots.find(worn_slot(helmet))<slots.find("ring2"),"ring2 is empty and after the helmet's slot"):return
	var scene: Node=view.presentation().scene
	# The next publish carries both: the ring as _equip_or_acquire_item writes
	# it, and the blessing of the helmet, whose worn record does not change.
	w.equipped_items["ring2"]=(w.item_instances[ring].record as Dictionary).duplicate(true)
	w.equipped_items["ring2"]["instance_id"]=ring
	if not check(await bless(helmet),"축복 부여 blesses the worn helmet"):return
	check(view.presentation().scene==scene and view._live_slots.ring2.row.record.get("instance_id")==ring,"the open window took the new ring")
	check(built_panel(char_icon(helmet))=="Panel_Fx_Common","and the helmet's glint (%s)" % built_panel(char_icon(helmet)))
	if not check(await swipe_to(ring),"a swipe shows the new ring"):return
	var button: Control=button_for(scene,"activate",["ring2"])
	if check(button!=null,"the new ring's slot has its button"):
		await tap(center(button))
		check(controller.item_tooltip_is_open() and controller.item_tooltip().reference==reference(ring),"a tap on it opens its detail")
	controller.close_item_tooltip()
	hud._close_workspace()
	await frames(3)

func crafted() -> void:
	if not check(await grant([[SNAPPER,2,1,1]]),"issue craft 40021's materials (+1 스냅퍼의 용사 반지 x2)"):return
	var before: Dictionary=w.item_instances.duplicate()
	var opened: Dictionary=controller.try_open_production_window(w,CRAFT)
	await frames(10)
	var window: Object=controller.get("_production_window")
	if not check(opened.get("ok",false) and window!=null and window.is_open(),"the original 제작 window opens: "+str(opened.get("code",""))):return
	window._craft_confirmed(1,CRAFT,1)
	for i: int in range(600):
		await process_frame
		if controller.feature_window_is_open("craft_result"):break
	var made: String=""
	for id: String in w.item_instances:
		if not before.has(id) and item_class(id)==SNAPPER:made=id
	if not check(not made.is_empty() and int(w.item_instances[made].record.source_bless_raw)==2,"craft 40021 gives a blessed ring: "+str(hud.message_label.text)):return
	if check(controller.feature_window_is_open("craft_result"),"the original 제작 결과 opens"):
		await frames(60)
		var result: Object=controller.feature_window("craft_result")
		var fx: Array=result._scene.find_children(FX.NODE_NAME+"*","",true,false)
		check(fx.size()==1 and str(fx[0].get_meta("panel",""))=="Panel_Fx_Common" and fx[0].is_visible_in_tree(),"제작 결과 shows the crafted blessed ring's glint (%d)" % fx.size())
		await picture("craft_result_blessed")
	controller.close_feature_windows("")
	controller.close_production_window()
	if check(await open_bag(),"the bag opens after the craft"):
		check(panel_of(bag_icon(made))=="Panel_Fx_Common","the crafted blessed ring glints in the bag (%s)" % panel_of(bag_icon(made)))
		await picture("bag_crafted")
	hud._close_workspace()
	await frames(3)
	if check(await wear(made),"the crafted ring is worn: "+str(hud.message_label.text)) and check(await open_character(),"캐릭터 정보 opens with it"):
		var view: RefCounted=controller._character_view
		view._page_view.set_page_index(0);view._page_index=0;view.refresh()
		await frames(3)
		check(fx_of(char_icon(made))==null or not fx_of(char_icon(made)).can_process(),"a slot on the page out of view does not animate")
		check(await swipe_to(made),"a swipe shows the crafted ring")
		check(panel_of(char_icon(made))=="Panel_Fx_Common","the worn crafted ring glints (%s)" % panel_of(char_icon(made)))
		for i: int in range(4):await picture("char_crafted_%d" % i)
		var scene: Node=controller._character_view.presentation().scene
		hud._close_workspace()
		await frames(3)
		check(not is_instance_valid(scene) or processing(scene)==0,"no glint runs in the closed 캐릭터 정보")

## 비법서 제작 결과 (Compose_Roulette): its authored Fx_Item_Bless nodes of the
## blessed cells play in the item's grade panel, the others are not built.
func secret_craft() -> void:
	var window: RefCounted=preload("res://scripts/ui/original_ui/source_main_gacha_craft_result_window.gd").new()
	if not check(window.configure(controller._pack,hud).get("ok",false),"비법서 제작 결과 configures"):return
	var opened: Dictionary=window.open(controller._coordinates,[{"item_class_id":RING,"bless_raw":2,"name":"r"},{"item_class_id":RING,"bless_raw":1,"name":"r"}],
		{"output":{"item_class_id":SNAPPER,"bless_raw":2,"name":"s","amount":1,"enchant":0}},{"reduced_motion":true})
	if not check(opened.get("ok",false),"비법서 제작 결과 opens: "+str(opened)):return
	await frames(5)
	for row: Array in [[0,"Panel_Fx_Unique"],[1,""],[5,"Panel_Fx_Common"]]:
		var player: Node=window._player(window.P_ITEM+"Item_%d/Fx_Item_Bless" % row[0])
		var located: Dictionary=TREE.locate(window._scene,window._out,window.P_ITEM+"Item_%d/Fx_Item_Bless" % row[0])
		var node: Node2D=located.player.source_nodes.get(located.offset) if located.get("ok",false) else null
		var visible: bool=node!=null and node.visible
		var playing: bool=player!=null and bool(player.playback_status().get("playing",false))
		var panels: Array=[]
		for name: String in FX.PANELS:
			if player!=null and player.find_child(name,true,false)!=null:panels.append(name)
		check(visible==(row[1]!="") and playing==(row[1]!="") and (row[1]=="" or panels==[row[1]]),"비법서 cell %d: %s (visible %s, playing %s, %s)" % [row[0],row[1],str(visible),str(playing),str(panels)])
	window.close()
	await frames(3)

func full_bag() -> void:
	var rows: Array=[]
	for i: int in range(40):rows.append([RING,1,2,0])
	if not check(await grant(rows),"issue forty blessed rings"):return
	hud._close_workspace()
	await frames(5)
	var count: int=int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))
	if not check(await open_bag(),"the bag opens with forty blessed rings"):return
	var view: RefCounted=controller._inventory_view
	evidence["open_nodes_added"]=int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))-count
	check_view(view,"at the top")
	await picture("bag_full")
	view.scroll_by(-700.0)
	await frames(3)
	check_view(view,"after a scroll")
	view.scroll_by(5000.0)
	await frames(3)
	check_view(view,"back at the top")
	# What the glints themselves cost: the same open bag, the world stopped,
	# with them running and hidden in turn.
	var glints: Array=view._scene.find_children(FX.NODE_NAME+"*","",true,false)
	var nodes: int=0
	for glint: Node in glints:nodes+=1+glint.find_children("*","",true,false).size()
	w.set_process(false)
	var fps: int=Engine.max_fps
	Engine.max_fps=0
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	var shown: Array=glints.filter(func(glint: Node) -> bool:return (glint as Node2D).visible)
	await frames(60)
	var rounds: Array=[]
	for i: int in range(4):
		for on: bool in [true,false]:
			for glint: Node in shown:(glint as Node2D).visible=on
			await frames(5)
			var step: Dictionary=await cost(60)
			step["glints"]=shown.size() if on else 0
			rounds.append(step)
	for glint: Node in shown:(glint as Node2D).visible=true
	w.set_process(true)
	Engine.max_fps=fps
	evidence["rounds"]=rounds
	var held: int=OS.get_static_memory_usage()
	for glint: Node in glints:glint.free()
	evidence["glints"]={"built":glints.size(),"shown":shown.size(),"nodes":nodes,"kb":int((held-OS.get_static_memory_usage())/1024.0)}
	view.refresh()
	await frames(10)
	var scene: Node=view._scene
	hud.toggle_inventory()
	await frames(3)
	check(not controller.inventory_is_open() and (not is_instance_valid(scene) or processing(scene)==0),"no glint runs in the closed bag")

func check_view(view: RefCounted, label: String) -> void:
	var inside: int=0
	var wrong: Array=[]
	for reference_value: String in view._hits:
		var icon: Node2D=view._hits[reference_value].native_slot_scene.source_nodes[view.Slots.ICON]
		var fx: Node2D=fx_of(icon)
		if fx==null:continue
		var origin: Transform2D=icon.get_global_transform_with_canvas()
		var seen: bool=false
		for corner: Vector2 in [Vector2(-31,-31),Vector2(31,-31),Vector2(-31,31),Vector2(31,31)]:
			seen=seen or view._inside_scroll_view(origin*corner)
		inside+=int(seen)
		if (fx.is_visible_in_tree() and fx.can_process())!=seen:wrong.append(reference_value.get_slice("@@@",1))
	evidence["view "+label]={"built":view._hits.size(),"seen":inside,"running":running(view._scene)}
	check(inside>0 and wrong.is_empty(),"%s exactly the slots in view animate: %s %s" % [label,str(evidence["view "+label]),str(wrong)])

func cost(count: int) -> Dictionary:
	var started: int=Time.get_ticks_usec()
	var process: float=0.0
	for i: int in range(count):
		await process_frame
		process+=Performance.get_monitor(Performance.TIME_PROCESS)
	return {"frame_ms":snappedf((Time.get_ticks_usec()-started)/1000.0/count,0.001),"process_ms":snappedf(process*1000.0/count,0.001),"nodes":int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)),
		"objects":int(Performance.get_monitor(Performance.OBJECT_COUNT)),"static_mb":snappedf(Performance.get_monitor(Performance.MEMORY_STATIC)/1048576.0,0.01),
		"draw_calls":int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))}
