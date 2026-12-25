extends SceneTree
const DOUBLE_TAP=preload("res://tests/support/double_tap.gd")
const Dismantle=preload("res://scripts/domination/domination_stone_dismantle.gd")
## Opt in only with a disposable XDG_DATA_HOME and private extended UI.
const QA=preload("res://tests/qa_class_selection.gd")
const Supply=preload("res://scripts/loot/patch523_item_inventory.gd")
const PRESENCE=preload("res://tests/pack_presence.gd")
const ORIGIN={"kind":"twilight_debug_catalog","initial_level_origin":"twilight_debug_default_zero"}
const MARKER="DOMINATION_DISMANTLE_RESULT"
const EXTENDED=preload("res://scripts/ui/original_ui/source_extended_scene_pack.gd")
const WINDOW=preload("res://scripts/ui/original_ui/source_main_domination_stone_window.gd")
var checks:=0
var failures: Array[String]=[]
var window: RefCounted
var world: Node
## The Tab_Dismantle record of add-on a9 is installed; the fusion needs none.
var whole: bool=false

func _initialize() -> void:
	if PRESENCE.absent(self,MARKER,"dismantling owned stones on actual Main"):return
	whole=not EXTENDED._extra_file(WINDOW.TAB_DISMANTLE,WINDOW.DISMANTLE_FILES[WINDOW.TAB_DISMANTLE]).is_empty()
	if OS.get_environment("TWILIGHT_DISPOSABLE_DOMINATION_TEST")!="1":
		printerr("Disposable profile required")
		quit(2)
		return
	call_deferred("_run")

func check(value: bool, what: String) -> bool:
	checks+=1
	if not value:
		failures.append(what)
		printerr("DOM_FAIL ",what)
	return value

func frames(n: int) -> void:
	for i in n:await process_frame

func tap(area: Control) -> void:
	var at: Vector2=area.get_global_transform_with_canvas()*(area.size*0.5)
	await touch_point(at)

func touch_point(at: Vector2) -> void:
	for pressed: bool in [true,false]:
		var event:=InputEventScreenTouch.new()
		event.position=at
		event.pressed=pressed
		root.push_input(event,true)
		await process_frame
	await frames(3)

func button(method: String, args: Array=[], menu: Node=null) -> Control:
	var scene: Node=menu if menu!=null else window._scene
	for node: Node in scene.find_children("*","Node2D",true,false):
		if not node.has_meta("source_button"):continue
		var b: Variant=node.get_meta("source_button")
		if b._activation.get_method()!=method or (menu==null and b._activation.get_bound_arguments()!=args) or not b._input_available():continue
		var a: Control=b._input_area
		var point: Vector2=a.get_global_transform_with_canvas()*(a.size*0.5)
		if root.get_visible_rect().has_point(point) and b._hit_viewport(point):return a
	return null

func click(method: String, args: Array=[]) -> bool:
	var b:=button(method,args)
	if not check(b!=null,method+str(args)):return false
	await tap(b)
	return true

func grant(id: int, count: int) -> Dictionary:
	return {"item_class_id":id,"amount":count,"bless_raw":1,"enchant":0}

func snapshot() -> Array:
	return [world.inventory.duplicate(true),world.item_instances.duplicate(true),world.gold,FileAccess.get_sha256(world.save_path())]

func _run() -> void:
	root.size=Vector2i(2048,919)
	world=load("res://Main.tscn").instantiate()
	root.add_child(world)
	world.set_process(false)
	world.save_timer=-100000
	if check(not FileAccess.file_exists(world.save_path()) and QA.enter_game(world),"empty profile"):
		await frames(14)
		world.player.set_physics_process(false)
		world.field_population.set_process(false)
		world._clear_monsters()
		world.level=93
		if whole:await exercise()
		else:await fuse_then_equip(world.domination_stones,world.hud,ORIGIN,9)
	print(MARKER," ",JSON.stringify(PRESENCE.partial({"checks":checks,"failures":failures},whole,"dismantling: the Tab_Dismantle record of add-on a9")))
	world.queue_free()
	await process_frame
	quit(0 if failures.is_empty() else 1)

func open_stones(h: Node) -> bool:
	var opener:=button("open_menu",[],h.original_main_ui_controller._menu_scene)
	if not check(opener!=null,"visible menu button"):return false
	await tap(opener)
	await frames(4)
	var tile: Control=h.workspace.find_child("MenuTile_domination_stone",true,false)
	if not check(tile!=null,"menu tile"):return false
	h.menu_scroll_view.ensure_control_visible(tile)
	await frames(3)
	await tap(tile)
	window=h.original_main_ui_controller._domination_window
	return check(window!=null and window.is_open(),"open original stone window")

func exercise() -> void:
	var r: RefCounted=world.domination_stones
	var h: Node=world.hud
	var eligible:=0
	var events:=0
	for row: Dictionary in r.contract().items.values():
		var amount:=Dismantle.fragments_for(row)
		if str(row.name).begins_with("[디펜스]"):
			if amount==0:events+=1
		elif amount==int(row.merge_price) and amount>0:eligible+=1
	check(eligible==45 and events==45,"normal and event rows")
	var origin: Dictionary=ORIGIN
	check(not Supply.stage(world,[grant(338011,1)],origin).ok,"event variant not issued")
	if not check(Supply.commit(world,[grant(323353,9),grant(323543,1),grant(323693,1)],origin),"grant stones"):return
	var owned: Array=r.bag_stones()
	if not check(owned.size()==11,"physical stone inputs"):return
	var rare: Array=owned.filter(func(stone: Dictionary)->bool:return stone.info.grade==3)
	if not check(rare.size()==9,"rare fixtures"):return
	var equip: String=rare[0].instance_id
	var locked: String=rare[1].instance_id
	if not check(r.equip(equip,1).ok,"equip extra slot"):return
	world.ui_preferences.get_or_add("item_locks",{})[rare[1].record.name+"@@@"+locked]=true
	check(not Dismantle.commit(r,[equip]).ok and not Dismantle.commit(r,[locked]).ok,"equipped and locked rejected")
	if not check(world._save_game(true)==OK,"baseline"):return
	if not await open_stones(h):return
	if not await click("_dismantle"):return
	if not check(window._tab=="dismantle","tab mounted"):return
	print("DOM_MOUNT ",window.last_result)
	var before:=snapshot()
	var lock_at: int=-1
	var normal: Dictionary={}
	for i: int in window._inventory_stones.size():
		var item: Dictionary=window._inventory_stones[i]
		check(item.instance_id!=equip,"no equipped slot")
		if item.instance_id==locked:lock_at=i
		else:normal[item.info.grade]=i
	if not check(lock_at>=0 and normal.size()==3,"visible grades"):return
	for i in 2:await click("_inventory_pressed",[lock_at])
	check(window._materials.is_empty(),"locked taps ignored")
	await click("_material_grade",[3])
	await click("_bulk_materials")
	if not check(window._materials.size()==6 and not locked in window._materials,"six maximum"):return
	var six: Array=window._materials.duplicate()
	var seventh: String=window._inventory_stones[normal[4]].instance_id
	var seven: Array=six.duplicate()
	seven.append(seventh)
	check(Dismantle.quote(r,six).ok and not Dismantle.commit(r,seven).ok,"six/seven boundary")
	for i in 2:await click("_inventory_pressed",[normal[4]])
	check(window._materials==six,"seventh not registered")
	await click("_clear_materials")
	check(window._materials.is_empty() and snapshot()==before,"reset no transaction")
	for grade: int in [3,4,5]:
		await click("_inventory_pressed",[normal[grade]])
		check(window._materials.size()==grade-3,"first touch only")
		await click("_inventory_pressed",[normal[grade]])
		check(window._materials.size()==grade-2,"second touch registers")
	var mixed: Array=window._materials.duplicate()
	if not check(int(Dismantle.quote(r,mixed).get("amount",0))==441,"preview 441"):return
	print("DOM_PREVIEW ",window.last_result)
	check(window.last_result.filled.pictures==4,"three stones and reward icon")
	var start:=button("_commit_materials")
	if not check(start!=null,"start enabled"):return
	var at: Vector2=start.get_global_transform_with_canvas()*(start.size*0.5)
	world.source_save_blocked=true
	await click("_commit_materials")
	world.source_save_blocked=false
	check(snapshot()==before and window._materials==mixed,"rejection preserves disk and selection")
	await click("_commit_materials")
	print("DOM_RECEIVED ",window.last_result," ",h.message_label.text)
	if not check(window._received==441 and window._materials.is_empty(),"settled once"):return
	check(window.last_result.filled.clip=="Active" and window.last_result.filled.pictures==1,"original result effect")
	var reward: String=world._catalog_item_from_source_id("m523:item:323853").name
	check(int(world.inventory.get(reward,0))==441,"engraved fragments")
	var after:=snapshot()
	await touch_point(at)
	check(button("_commit_materials")==null,"start disabled")
	check(not Dismantle.commit(r,mixed).ok and snapshot()==after,"second tap and replay refused")
	var box: Dictionary=window._locate(window._scene,window._last_out,"Nd_Dismantle/DominationStone_DismantleBox")
	var fx: Variant=box.player.source_nodes[box.offset].get_meta("source_project_player")
	var playback: Dictionary=fx.playback_status()
	print("DOM_EFFECT ",playback)
	check(playback.clip=="Active" and playback.frame>30 and fx.is_visible_in_tree(),"result clip advances")
	var title: Variant=fx.source_nodes[9960].get_meta("source_text")
	check(title.is_visible_in_tree() and title.original_options.text.contains("441"),"result amount drawn")
	for item: Dictionary in owned:
		check(world.item_instances.has(item.instance_id)==(not mixed.has(item.instance_id)),"selected IDs only")
	await click("_close_requested")
	check(window._narrow_pack==null and not window._pack.manifest.scenes.has(window.TAB_DISMANTLE),"closing lets the dismantle records go")
	world._load_game(true)
	await frames(6)
	check(int(world.inventory.get(reward,0))==441 and r.is_extra_equipped(equip) and world.item_instances.has(locked),"reload")
	check(not Dismantle.commit(r,mixed).ok and int(world.inventory[reward])==441,"no replay")
	if not await open_stones(h):return
	await frames(5)
	if window._tab!="dismantle":await click("_dismantle")
	await click("_material_grade",[3])
	await click("_bulk_materials")
	if not check(window._materials.size()==6,"remaining six selected"):return
	await click("_commit_materials")
	check(window._received==6 and int(world.inventory.get(reward,0))==447,"six more go to same stack")
	await click("_close_requested")
	world._load_game(true)
	await frames(6)
	check(int(world.inventory.get(reward,0))==447 and r.bag_stones().size()==1 and r.bag_stones()[0].locked,"six persisted, locked stone left")
	await fuse_then_equip(r,h,origin)

## The odds popup belongs to the registered stones, and a result left without
## 확인 does not hold the 지배석 tab.
func fuse_then_equip(r: RefCounted, h: Node, origin: Dictionary, stones: int=7) -> void:
	if not check(Supply.commit(world,[grant(323353,stones)],origin),"stones to fuse"):return
	if not await open_stones(h):return
	if window._tab!="fusion" and not await click("_select_tab",["fusion"]):return
	var free: Array=range(window._inventory_stones.size()).filter(func(at: int) -> bool:return not window._inventory_stones[at].locked).slice(0,5)
	for at: int in free:await click("_inventory_pressed",[at])
	if not check(window._fusion.size()==5,"five registered: %s"%[window._fusion]):return
	if not await click("_fusion_probability"):return
	check(is_instance_valid(window._popup),"the odds of five")
	await click("_fusion_remove",[4])
	check(window._fusion.size()==4 and not is_instance_valid(window._popup),"another selection puts the old odds away")
	var count: int=r.bag_stones().size()
	var cost: int=r.merge_cost()
	var price: Dictionary=window._locate(window._scene,window._last_out,window.P_FUSION+"Nd_Btn_Fusion/Btn_Fusion/Normal/Label_Amount")
	var label: Node=price.player.source_nodes[price.offset]
	check(cost==1000000 and label.is_visible_in_tree() and "".join(label.get_meta("source_text").source_lines)=="1,000,000","the original price is on the button")
	var start: Dictionary=window._locate(window._scene,window._last_out,window.P_FUSION+"Nd_Btn_Fusion/Btn_Fusion/Normal/Label")
	check(start.player.source_nodes[start.offset].position.x==61.0,"합성 시작 stands beside the price, as authored")
	world.gold=cost-1
	check(world._save_game(true)==OK,"saved before the refusals")
	var before:=snapshot()
	if not await click("_merge_requested"):return
	check(h.get_node_or_null("Root/TwilightConfirmation")==null and str(h.message_label.text)=="아데나가 부족합니다." and snapshot()==before,"short of adena: refused, nothing used: "+str(h.message_label.text))
	world.gold=cost*2+7
	check(world._save_game(true)==OK,"saved with the price in hand")
	before=snapshot()
	if not await click("_merge_requested"):return
	if not await answer(h,"cancel_button"):return
	check(snapshot()==before and window._fusion.size()==4,"취소 uses nothing")
	world.source_save_blocked=true
	if not await click("_merge_requested"):return
	if not await answer(h,"confirm_button"):return
	check(snapshot()==before and window._fusion.size()==4 and window._result.is_empty(),"a refused save keeps stones and adena: "+str(h.message_label.text))
	world.source_save_blocked=false
	if not await click("_merge_requested"):return
	if not await answer(h,"confirm_button"):return
	await frames(2)
	var merged: Array=snapshot()
	# Where 확인 comes in: a press on it would clear the result.
	var ok: Dictionary=window._locate(window._scene,window._last_out,window.P_FUSION+"Nd_Btn_Ok/Btn_Ok")
	var area: Control=ok.player.source_nodes[ok.offset].get_meta("source_button")._input_area
	var below: Vector2=area.get_global_transform_with_canvas()*(area.size*0.5)
	var skipped: Dictionary=await DOUBLE_TAP.skip(self,world,window,below)
	check(DOUBLE_TAP.good(skipped) and not window._result.is_empty() and snapshot()==merged,"two quick taps stop the reel on the stone and do not press 확인: "+str(skipped))
	await preload("res://tests/support/touch_calm.gd").wait(self)
	check(world.gold==cost+7,"paid once: %d"%world.gold)
	if not check(not window._result.is_empty() and r.bag_stones().size()==count-3,"four become one"):return
	var made: String=str(window._result.instance_id)
	world._load_game(true)
	await frames(3)
	check(world.gold==cost+7 and world.item_instances.has(made) and r.bag_stones().size()==count-3,"the merge and its price are saved together")
	if not await click("_select_tab",["power"]):return
	if not await click("_stone_tapped",[0]):return
	var pick: int=range(window._inventory_stones.size()).filter(func(at: int) -> bool:return not window._inventory_stones[at].locked)[0]
	var id: String=window._inventory_stones[pick].instance_id
	await click("_inventory_pressed",[pick])
	check(str(r.slot(0).get("instance_id",""))==id,"the tapped stone is worn right after a fusion")

## Touches a button of the 합성 question.
func answer(h: Node, part: String) -> bool:
	var dialog: Control=h.get_node_or_null("Root/TwilightConfirmation")
	if not check(dialog!=null,"합성 asks first"):return false
	await tap(dialog.get(part))
	await frames(3)
	return check(h.get_node_or_null("Root/TwilightConfirmation")==null,part+" closes the question")
