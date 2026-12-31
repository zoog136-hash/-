extends SceneTree
## The full menu's TWILIGHT-only "추가 기능" tiles with the original UI pack
## (--source523-pack) on actual Main (user decision 2026-12-22: keep only the
## tiles whose destination the original menu or another original screen
## cannot reach). By real screen touches:
## - the original menu shows the 14 kept extra tiles and none of the six whose
##   screen another original route opens (renewal_hud.ORIGINAL_ROUTE_TILES);
## - each of those six original routes opens the same original window the
##   removed tile opened: 카드 교체 (HUD 카드 교체 button), 전투 기록 (HUD chat
##   button, then 설정 > 전체 > 확인 lists every record), 인형 탐험 (마법인형 >
##   탐험), 용해·질서의 연금 (연금술 > 질서), 쿠폰 코드 (설정 > 정보, the coupon
##   field), 장비 강화 (가방 > 아이템 > 상세 > 강화);
## - the kept 창고 tile (user decision pending) is recorded on a hunting map:
##   whether it opens the 창고 away from town.
const QA=preload("res://tests/qa_class_selection.gd")
const PRESENCE=preload("res://tests/pack_presence.gd")
const Menu=preload("res://scripts/ui/original_ui/source_main_menu_bindings.gd")
const Shell=preload("res://tests/source_full_menu_shell_main_test.gd")
const KEPT: Array[String]=["status_board","content523","field_activities523","ai_users","clan_manage523","forge523","combinations","quick_change523","quick_summon523","death523","warehouse","class_select","save","save_export"]
var checks: int=0
var failures: Array[String]=[]
var evidence: Dictionary={}
var world: Node
var hud: Node
var controller: Node

func check(ok: bool, label: String) -> bool:
	checks+=1
	if not ok:
		failures.append(label)
		printerr("MENU_ORIGINAL_ROUTES_FAIL: ",label)
	return ok

func _initialize() -> void: call_deferred("run")

func frames(count: int=6) -> void:
	for i: int in count:await process_frame

func tap(control: Control, label: String) -> bool:
	if not check(is_instance_valid(control) and control.is_visible_in_tree(),"visible: "+label):return false
	var point: Vector2=control.get_global_transform_with_canvas()*(control.size*.5)
	if not check(root.get_visible_rect().has_point(point),"on screen: "+label):return false
	for down: bool in [true,false]:
		var event:=InputEventScreenTouch.new();event.pressed=down;event.position=point
		root.push_input(event,true)
		await process_frame
	await frames(8)
	return true

func find_button(node: Node,method: String,argument: String="") -> Control:
	if node is CanvasItem and not node.is_visible_in_tree():return null
	if node.has_meta("source_button"):
		var btn: Variant=node.get_meta("source_button")
		if is_instance_valid(btn) and "_activation" in btn and btn._activation.is_valid() and btn._input_available():
			if str(btn._activation.get_method())==method and (argument.is_empty() or argument in str(btn._activation.get_bound_arguments())):return btn._input_area
	for child: Node in node.get_children():
		var item:=find_button(child,method,argument)
		if item!=null:return item
	return null

func press(method: String, label: String, argument: String="") -> bool:
	return await tap(find_button(hud,method,argument),label)

func reset() -> void:
	hud._close_workspace()
	for key: String in controller._feature_windows:controller.close_feature_windows(key)
	await frames(4)

func open_menu() -> bool:
	await reset()
	return await tap(Shell.area(controller._menu_scene,Menu.ALL),"≡ menu")

func menu_tile(id: String) -> bool:
	if not await open_menu():return false
	var tile: Control=hud.workspace.find_child("MenuTile_"+id,true,false)
	if not check(tile!=null,"menu tile "+id):return false
	var parent:=tile.get_parent()
	while parent!=null and parent!=hud:
		if parent is ScrollContainer:parent.ensure_control_visible(tile)
		parent=parent.get_parent()
	await frames(4)
	return await tap(tile,"menu tile "+id)

func tiles() -> void:
	if not await open_menu():return
	var shown: Array=[]
	for tile: Control in hud.menu_tiles:shown.append(str(tile.name).trim_prefix("MenuTile_"))
	var extras: Array=shown.filter(func(id: String) -> bool: return not id in hud.ORIGINAL_MENU_CELLS)
	evidence["extra_tiles"]=extras
	check(extras.size()==KEPT.size() and KEPT.all(func(id: String) -> bool: return extras.has(id)),"the original menu keeps exactly the 14 extra tiles (%s)" % str(extras))
	for id: String in hud.ORIGINAL_ROUTE_TILES:check(not shown.has(id),"no tile beside its original route: "+id)
	var stone: Control=hud.workspace.find_child("MenuTile_domination_stone",true,false)
	check(stone!=null and stone.has_meta("source_menu_face") and controller._domination_window==null,"the original 지배석 tile is drawn without its window")

func card_change() -> void:
	await reset()
	if await press("_change_card_pressed","HUD 카드 교체"):
		check(hud.active_section=="card_swap523" and controller.feature_window_is_open("card_change"),"HUD 카드 교체 opens the original card change window (card_swap523)")

func combat_log() -> void:
	await reset()
	if not await tap(controller._quickslot_view._chat_button,"HUD chat"):return
	var window: RefCounted=controller.feature_window("combat_log")
	if not check(hud.active_section=="log" and window!=null and window.is_open(),"HUD chat opens the original combat log (log)"):return
	if not await press("_filter_open","채팅 설정"):return
	if not await tap(find_button(window._filters,"_choose","false"),"전체"):return
	if not await press("_apply","확인"):return
	check(not window.system_only,"설정 > 전체 > 확인 lists every record, as the 전투 기록 tile did")

func explore() -> void:
	if not await menu_tile("마법인형"):return
	if await press("_explore_requested","마법인형 > 탐험"):
		check(hud.active_section=="doll_explore" and controller.feature_window_is_open("doll_explore"),"마법인형 > 탐험 opens the original doll explore window (expedition)")

func order_refine() -> void:
	if not await menu_tile("refine523"):return
	if await press("_choose_order","연금술 > 질서"):
		check(hud.active_section=="refine523" and controller.refine_window_is_open(),"연금술 > 질서 opens the original Refine_All (bless_refine523)")

func coupon() -> void:
	if not await menu_tile("settings"):return
	if not await press("_tab_requested","정보 tab","info"):return
	var window: RefCounted=controller.feature_window("options")
	check(window!=null and window.is_open() and window.tab=="info" and find_button(hud,"_coupon_requested")!=null,"설정 > 정보 shows the coupon field and 확 인 (promo_code)")

func enhance() -> void:
	await reset()
	if not await press("open_inventory","HUD 가방"):return
	await frames(6)
	var reference: String=""
	# The starting knight carries a 장검 (an empty bag has nothing to enhance,
	# and the original route starts from the item).
	for id: String in world.item_instances:
		if str(world.item_instances[id].get("name","")).contains("장검"):
			reference=str(world.item_instances[id].name)
			break
	evidence["enhance_item"]=reference
	if not check(not reference.is_empty(),"an equipment item in the starting bag"):return
	if not await press("select_reference",reference+" slot",reference):return
	if not await press("_open_slot_detail",reference+" detail",reference):return
	if await press("_tooltip_enhance","상세 > 강화",reference):
		check(hud.active_section=="enhance" and controller.enchant_window_is_open(),"가방 > 아이템 > 강화 opens the original Enchant_All (enhance)")

## The kept 창고 tile on a hunting map (user decision pending).
func warehouse_in_field() -> void:
	# A walkable point outside every original village (field_map.is_safe:
	# TerritoriesVillage), reached from the start town by large offsets.
	var map: Variant=world.field_map
	if not check(map!=null and map.has_method("is_safe"),"field map with village rules"):return
	var start: Vector2=world.player.global_position
	var landed: Dictionary={}
	for distance: float in [3000.0,6000.0,9000.0]:
		for step: int in 8:
			var spot: Vector2=start+Vector2.RIGHT.rotated(TAU*step/8.0)*distance
			if map.has_method("nearest_safe_click_destination"):spot=map.nearest_safe_click_destination(spot)
			if not spot.is_finite() or map.is_safe(spot):continue
			landed={"at":str(spot),"region":str(map.region_at(spot).get("name",""))}
			world.player.global_position=spot
			break
		if not landed.is_empty():break
	if not check(not landed.is_empty(),"a walkable point outside the villages"):return
	world.player.camera.reset_smoothing()
	world.player.clear_click_path()
	await frames(30)
	landed["safe_here"]=map.is_safe(world.player.global_position)
	if not await menu_tile("warehouse"):return
	await frames(6)
	landed["storage_opened"]=controller.storage_window_is_open()
	landed["section"]=str(hud.active_section)
	landed["message"]=str(hud.message_label.text)
	evidence["warehouse_in_field"]=landed

func finish(mounted: bool) -> void:
	var result: Dictionary={"checks":checks,"failures":failures,"mounted":mounted,"evidence":evidence}
	print("MENU_ORIGINAL_ROUTES_RESULT ",JSON.stringify(PRESENCE.partial(result,mounted,"the original full menu and routes on actual Main")))
	if is_instance_valid(world):world.queue_free()
	await frames(2)
	quit(0 if failures.is_empty() else 1)

func run() -> void:
	world=load("res://Main.tscn").instantiate()
	root.add_child(world)
	if not check(QA.enter_game(world),"actual Main entry"):
		await finish(false)
		return
	await QA.wait_for_aden_source(self,world)
	world.save_timer=-100000
	hud=world.hud
	controller=hud.get("original_main_ui_controller")
	var mounted: bool=is_instance_valid(controller) and controller.get("_pack")!=null and controller.get("_menu_scene")!=null
	if not mounted:
		# Pack-free: the menu keeps every tile, these six included.
		hud.toggle_menu()
		await frames(4)
		for id: String in hud.ORIGINAL_ROUTE_TILES:check(hud.menu_page.find_child("MenuTile_"+id,true,false)!=null,"pack-free menu keeps "+id)
		await finish(false)
		return
	await frames(30)
	await tiles()
	await card_change()
	await combat_log()
	await explore()
	await order_refine()
	await coupon()
	await enhance()
	await warehouse_in_field()
	await finish(true)
