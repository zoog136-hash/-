extends "res://tests/original_trade_actions_main_audit.gd"
## Run with a fresh XDG profile and the original 523 definitions, UI, map
## contract and terrain. The full visual suite needs a rendering display. Interact
## with the authored UI through the Viewport at a mobile aspect ratio.
const TRAVEL = preload("res://scripts/maps/current523_map_teleport.gd")
const OMAN = preload("res://scripts/maps/current523_oman_travel.gd")
const COMPETITION = preload("res://scripts/dungeons/competition_dungeon523.gd")
const ITEM_EFFECTS = preload("res://scripts/loot/source523_item_effects.gd")
const ITEM_USE = preload("res://scripts/loot/patch523_item_use.gd")
const LOADER = preload("res://scripts/boot/dungeon_loading.gd")
const TOWER := 182
const FLOOR_SCROLL := 19352
var baseline: bool
var missing_terrain: bool

func run() -> void:
	if OS.get_environment("TWILIGHT_MAP_TRAVEL_AUDIT") != "1" or OS.get_environment("XDG_DATA_HOME").is_empty() or FileAccess.file_exists("user://twilight_v20_save.json"):
		printerr("Map travel audit requires a fresh isolated original-pack profile")
		quit(2)
		return
	baseline = "--baseline" in OS.get_cmdline_user_args()
	missing_terrain = "--missing-terrain" in OS.get_cmdline_user_args()
	var forest_case: bool = "--forest-pass" in OS.get_cmdline_user_args()
	if DisplayServer.get_name() == "headless" and not forest_case:
		printerr("Map travel audit needs frame_post_draw to verify presented ground")
		quit(2)
		return
	root.size = Vector2i(960,432)
	Engine.max_fps = 60
	preload("res://scripts/boot/build_flags.gd").release_screens_preview = true
	if await _enter_main():
		world.background_save_enabled = false
		world.background_transactions_enabled = false
		world.level = 90
		world.gold = 5000000
		world.inventory["다이아"] = 100
		world.mark_ownership_changed()
		check(world._save_game(true) == OK, "store the single test character's funds")
		if forest_case:
			await _forest_pass_travel()
		elif "--tower-and-refusal" in OS.get_cmdline_user_args():
			await _restricted_map()
			await _dungeon_visit()
		else:
			await _audit_travel()
	elif is_instance_valid(world):
		evidence["startup"] = [world.loading_readiness(),world.current523_aden_play_problem]
	if is_instance_valid(world): world.queue_free()
	await frames()
	print("ORIGINAL_MAP_TRAVEL_RESULT ",JSON.stringify({"checks":checks,"failures":failures,"evidence":evidence}))
	quit(0 if failures.is_empty() else 1)

## Exercise one tariff from the visible area tab. This case checks the wallet,
## map cell and disk save, so it can also run with the headless display driver.
func _forest_pass_travel() -> void:
	var row: Dictionary = TRAVEL.destination("m523area:10042")
	if not check(row.get("land_teleport_id") == 15741 and row.get("price") == 100000, "the original forest tariff is installed"): return
	var pass_name: String = str(world.source_item_definition(359751).get("native_record", {}).get("name", ""))
	if not check(not pass_name.is_empty() and _count(pass_name) == 0 and _ids(pass_name).is_empty(), "the disposable knight has no forest pass"): return
	world.gold = 99999
	if not check(world._save_game(true) == OK, "save the initial wallet"): return
	var before: Array = _wallet_and_land()
	var minimap: Control = world.field_minimap
	if not check(is_instance_valid(minimap) and minimap.is_visible_in_tree(), "the field HUD minimap is visible"): return
	if not await _hit(minimap, "open 월드맵 from the minimap"): return
	await frames(10)
	var map: Node = ui.get("_world_map")
	evidence["forest_map"] = world.hud.original_main_ui_status.get("world_map_selection", {}).duplicate()
	if not check(is_instance_valid(map) and map.is_open() and evidence.forest_map.get("image_applied", false), "the source Aden map picture is active"): return
	var tab: RefCounted = map.area_tab()
	if tab.filter() != "field":
		if not await _hit(_button_for(map._scene, "_set_filter", ["field"]), "field areas"): return
	if not await _tap_visible_row(map._scene, tab._content, "_select", [10042], "숨겨진 결계의 숲"): return
	if not check(int(tab.selected_area().get("area_id", 0)) == 10042, "the forest row is selected"): return
	if not await _hit(_button_for(map._scene, "_teleport_input", []), "이동하기 with insufficient adena"): return
	await _finish_travel()
	evidence["insufficient_reason"] = world.hud.message_label.text
	if not check(_wallet_and_land() == before and str(evidence.insufficient_reason).contains("부족"), "insufficient adena preserves the wallet, source cell, and save bytes"): return

	world.gold = 250000
	if not check(world._save_game(true) == OK, "save the funded wallet"): return
	var funded: Array = _wallet_and_land()
	world.equipment_collections.test_save_writer = func(_path: String, _data: Dictionary) -> Error: return ERR_CANT_CREATE
	var tapped: bool = await _hit(_button_for(map._scene, "_teleport_input", []), "이동하기 with a failing writer")
	await _finish_travel()
	world.equipment_collections.test_save_writer = Callable()
	evidence["failed_save_reason"] = world.hud.message_label.text
	if not check(tapped and _wallet_and_land() == funded and str(evidence.failed_save_reason).contains("저장 실패"), "a failed arrival save rolls back the location and charge"): return
	world._load_game(true)
	await frames(8)
	if not map.is_open():
		if not await _hit(minimap, "reopen the minimap for the same knight"): return
		await frames(8)
	if not check(map.is_open(), "the same knight can retry from the map"): return
	tab = map.area_tab()
	if tab.filter() != "field":
		if not await _hit(_button_for(map._scene, "_set_filter", ["field"]), "field areas after reload"): return
	if int(tab.selected_area().get("area_id", 0)) != 10042:
		if not await _tap_visible_row(map._scene, tab._content, "_select", [10042], "select forest after reload"): return
	if not await _hit(_button_for(map._scene, "_teleport_input", []), "이동하기 after reload"): return
	await _finish_travel()
	var disk: Variant = JSON.parse_string(FileAccess.get_file_as_string(world.save_path()))
	evidence["forest"] = {"origin":before[2], "arrival":world.orim_current_land(), "gold_before":funded[0], "gold_after":world.gold}
	if not check(not map.is_open() and _at(4, row.bounds), "the knight arrives inside the original forest landing box"): return
	if not check(world.gold == 150000 and disk is Dictionary and disk.get("gold") == 150000, "the forest fare is committed exactly once"): return
	var cell: Array = world.orim_current_land().cell
	var cursor: Dictionary = disk.get("character_source_cursor", {})
	check(cursor.get("native_land_id") == 4 and cursor.get("source_position") == [cell[0]+0.5, cell[1]+0.5], "the same save records the actual forest landing")
	await _return_with_departure_flags()
	await _field_works("Giran after return")

## The forest naturally has NoTeleportCome, but none of the three departure
## flags. Apply those flags to its territory in this process for the return test.
func _return_with_departure_flags() -> void:
	var controller: RefCounted = world._aden_play_controller()
	var definition: RefCounted = controller._source_portal_provider._definition(4, "Aden/")
	var original: Array = definition.land_attribute_rows(4)
	var with_flags: Array = original.duplicate()
	for type_id: int in [8, 234, 592]:
		with_flags.append({"ID":-type_id, "LandID":4, "TerritoryID":295231, "LandAttributeTypeID":type_id, "Value":1, "Param1":0, "Param2":0, "Param3":0})
	definition._scoped_land_attributes = with_flags
	var names: Array = controller.area_declarations(world.player.global_position)
	var declared := not ["NoTeleport", "NeverTeleport", "CannotEscape"].any(func(flag: String) -> bool: return flag not in names)
	if check(declared, "the return fixture exposes all three departure declarations"):
		var deadline := Time.get_ticks_msec() + 12000
		while world.portal_cooldown > 0.0 and Time.get_ticks_msec() < deadline: await process_frame
		world.hud.return_pressed.emit()
		await _finish_travel()
	definition._scoped_land_attributes = original
	var arrival: Dictionary = world.orim_current_land()
	evidence["return_fixture"] = {"flags":names, "arrival":arrival, "gold":world.gold}
	var point: Array = arrival.get("cell", [])
	check(arrival.get("land_id") == 4 and point.size() == 2 and preload("res://scripts/maps/current523_start_village.gd").in_village(Vector2i(point[0], point[1])) and world.gold == 150000, "return input leaves the restricted fixture and reaches Giran without a fee")

func _audit_travel() -> void:
	await _world_map_visit()
	if LOADER.busy(world): return
	await _return_to_giran()
	if missing_terrain:
		var before: Array = _wallet_and_land()
		await _teleport_area(11)
		evidence["missing_terrain"] = _message_on_screen()
		check(_wallet_and_land() == before and str(evidence.missing_terrain).contains("지형 자료"),"an installed manifest with withheld Claudia terrain leaves funds and location unchanged")
	world.level = 69
	var blocked: Array = _wallet_and_land()
	await _teleport_area(873)
	var blocked_window: RefCounted = ui.teleport_window()
	check(_wallet_and_land() == blocked and str(blocked_window.last_result.quote_reason).contains("70레벨"), "Hadin's original level gate leaves money and location unchanged")
	world.level = 90
	world.inventory["다이아"] = 0
	var poor: Array = _wallet_and_land()
	await _teleport_area(873)
	check(_wallet_and_land() == poor and str(blocked_window.last_result.quote_reason).contains("부족"), "insufficient diamonds leave location and saved bytes unchanged")
	world.inventory["다이아"] = blocked[1]
	var hadin: Array = _wallet_and_land()
	var moved: bool = await _teleport_area(873)
	if check(moved or baseline,"Hadin enters the training dungeon from the actual window"):
		evidence["training"] = _wallet_and_land()
		check(int(world.inventory.get("다이아",0)) == int(hadin[1])-10 and world.gold == hadin[0],"Hadin gem debit exactly once")
		await _arrived("training",873,28 if baseline else 48431)
	await _return_to_giran()
	var matched: Array = _wallet_and_land()
	moved = await _teleport_area(853)
	if check(moved or baseline,"Hadin enters the Giran Prison from the actual window"):
		check(int(world.inventory.get("다이아",0)) == int(matched[1])-10,"Giran Prison charges the Hadin price once")
		await _arrived("giran_prison",853,56 if baseline else 47772)
	await _return_to_giran()
	var rift: Array = _wallet_and_land()
	await _teleport_area(1061)
	evidence["rift"] = [_wallet_and_land(), _message_on_screen(), world._aden_play_controller().problem]
	if baseline:
		check(_wallet_and_land() == rift and str(world._aden_play_controller().problem).contains("BlockLoginEnter"), "baseline rejects the Rift on a login-only attribute")
	else:
		check(int(world.inventory.get("다이아",0)) == int(rift[1])-10,"Rift charges the original price once")
		await _arrived("rift",1061,47111)
	await _return_to_giran()
	if not baseline: await _restricted_map()
	var stable: Array = _wallet_and_land()
	world.equipment_collections.test_save_writer = func(_path: String, _data: Dictionary) -> Error: return ERR_CANT_CREATE
	await _teleport_area(12)
	world.equipment_collections.test_save_writer = Callable()
	check(_wallet_and_land() == stable,"rejected save preserves location, both currencies and saved bytes")
	await _dungeon_visit()

func _restricted_map() -> void:
	var before: Array = _wallet_and_land()
	if not check(await _teleport_area(962),"the formerly restricted Hadin route arrives through the original UI"): return
	var row: Dictionary = TRAVEL.destination("m523area:962")
	evidence["previously_restricted"] = _wallet_and_land()
	check(world.gold == before[0] and int(world.inventory.get("다이아",0)) == int(before[1])-int(row.price),"the previously restricted Hadin area charges the displayed diamonds once")
	await _arrived("previously_restricted",962,int(row.land_id))

func _world_map_visit() -> void:
	world.hud.toggle_map()
	await frames(12)
	var map: Node = ui.get("_world_map")
	if not check(is_instance_valid(map) and map.is_open(), "original world map opens: "+str(world.hud.original_main_ui_status.get("world_map",{}))): return
	check(map.last_result.get("selection",{}).get("ok",false) or map.last_result.get("image_applied",false), "the source Aden map is selected")
	var tab: RefCounted = map.area_tab()
	if not check(tab!=null and is_instance_valid(tab.get("_content")), "native area list is mounted"): return
	if tab.filter() != "village":
		if not await _hit(_button_for(map._scene,"_set_filter",["village"]), "world map village filter"): return
	if not await _tap_visible_row(map._scene,tab.get("_content"),"_select",[1041],"world map underground castle village"): return
	var wallet: int = world.gold
	if not await _hit(_button_for(map._scene,"_teleport_input",[]),"world map 이동하기"): return
	await _finish_travel()
	evidence["underground_village"] = _wallet_and_land()
	check(world.gold == wallet-10000, "world-map trip charges the displayed 10,000 adena")
	await _arrived("underground_village",1041,4 if baseline else 47151)

func _teleport_area(id: int) -> bool:
	if not ui.teleport_window_is_open():
		world.hud.open_npc_teleport()
		await frames(16)
	var window: RefCounted = ui.teleport_window()
	if not check(window!=null and window.is_open(),"the real Hadin/teleport window opens"): return false
	if not await _tap_visible_row(window._scene,window._content,"_select",["m523area:"+str(id)],"source teleport entry "+str(id)): return false
	if not check(window.selected()=="m523area:"+str(id),"the touched source destination remains selected"):return false
	var button: Control = _button_for(window._scene,"_teleport_input",[])
	if not await _hit(button,"source teleport 이동하기 / "+str(id)): return false
	await _finish_travel()
	print("MAP_TRAVEL_AREA ",id," ",world.orim_current_land()," ",_message_on_screen())
	return not window.is_open()

func _return_to_giran() -> void:
	if int(world.orim_current_land().get("land_id",-1)) == 4: return
	if await _teleport_area(20):
		await _arrived("giran_return",20,4)

func _dungeon_visit() -> void:
	if ui.teleport_window_is_open(): ui.close_teleport_window()
	world.hud.open_source_dungeons()
	await frames(10)
	var menu: RefCounted = ui.dungeon_window()
	if not check(menu!=null and menu.is_open(),"source Dungeon UI opens"):return
	if not await _hit(_button_for(menu._scene,"_set_tab",["world"]),"source 월드 던전 tab"):return
	var gold: int = world.gold
	if not check(menu.tab == "world","the original 월드 tab is selected"):return
	if not await _tap_dungeon_card(menu):return
	if not await _confirm_travel():return
	var arrival: Dictionary = COMPETITION.entry(TOWER).arrival
	check(_at(int(arrival.land_id),arrival.bounds) and world.gold==gold-100000,"dungeon UI reached the original Oman entrance and charged once")
	evidence["oman_entrance"] = world.orim_current_land()
	await _field_works("Oman entrance")
	if baseline:
		world.hud.open_npc_teleport()
		await frames()
		var window: RefCounted = ui.teleport_window()
		check(_button_for(window._scene,"_open_oman",[])==null,"baseline source field hides the Oman picker")
		return
	await _oman_floor()
	await _return_to_giran()

func _tap_dungeon_card(menu: RefCounted) -> bool:
	var scroller: RefCounted = menu._special
	var item_index: int = scroller.items.find_custom(func(item: Node2D) -> bool: return int(item.get_meta("competition523_dungeon_id",-1)) == TOWER)
	if not check(item_index >= 0,"the original World tab contains the Oman card"):
		evidence["dungeon_panel"] = [menu.last_result, menu.rows.size()]
		return false
	var clip: Control = _list_clip(scroller.content)
	for step: int in 10:
		var button: Control = _button_for(menu._scene,"_competition_pressed",[TOWER])
		if _touch_visible(button): return await _hit(button,"오만과 신념의 탑 entry")
		if clip == null: break
		var delta: float = clampf(-scroller.pitch*item_index,scroller.minimum,0.0)-scroller.at
		var shift: float = clampf(delta,-clip.size.x*0.65,clip.size.x*0.65)
		var origin := Vector2(clip.size.x*(0.16 if shift > 0 else 0.84),clip.size.y*0.5)
		var transform: Transform2D = clip.get_global_transform_with_canvas()
		await _swipe(transform*origin,transform*(origin+Vector2(shift,0.0)))
	evidence["dungeon_card"] = {"index":item_index,"at":scroller.at,"clip":is_instance_valid(clip),"card_visible":scroller.items[item_index].visible}
	return check(false,"the real horizontal dungeon list exposes the Oman card")

func _oman_floor() -> void:
	var rec: Dictionary = world.source_item_definition(FLOOR_SCROLL).get("native_record",{})
	if not check(not rec.is_empty(),"original 2F scroll definition"):return
	var stock: String = str(rec.name)
	if world._catalog_item_from_source_id(str(rec.sourceId)).is_empty():
		world.catalog_db["아이템"].append(rec)
		world._index_catalog_item_sources()
	if not check(SUPPLY.commit(world,[{"item_class_id":FLOOR_SCROLL,"amount":1,"bless_raw":1,"enchant":0}],{"kind":"twilight_debug_catalog","initial_level_origin":"twilight_debug_default_zero"}),"issue a single exact scroll to isolated profile"):return
	await _save_worker()
	var wait_until: int = Time.get_ticks_msec()+15000
	while world.portal_cooldown > 0.0 and Time.get_ticks_msec() < wait_until: await process_frame
	var eligibility: String = ITEM_USE.eligibility(world,rec)
	var prepared: Dictionary = ITEM_EFFECTS.prepare(world,rec,"teleport_location")
	evidence["oman_scroll_ready"] = [world.portal_cooldown,eligibility,prepared.get("reason",""),not OMAN.owned_travel_item(world,22802).is_empty()]
	world.hud.open_npc_teleport()
	await frames(14)
	var window: RefCounted = ui.teleport_window()
	if not await _hit(_button_for(window._scene,"_open_oman",[]),"original 오만의 탑 tab"):return
	if not await _tap_visible_row(ui._coordinates,null,"_choose",["m523oman:22802"],"original 오만의 탑 2층 row"):return
	if not await _confirm_travel():return
	check(_at(22802,[32730,32803,32730,32803]) and _count(stock)==0,"the 2F original scroll arrives at Locations 21272 and is consumed once")
	evidence["oman_floor"] = [world.orim_current_land(),_count(stock),_message_on_screen(),world._aden_play_controller().problem]
	await _field_works("Oman 2F")

func _confirm_travel() -> bool:
	await frames()
	var modal: Node = world.hud.get_node_or_null("Root/TwilightConfirmation")
	if not check(is_instance_valid(modal),"a native confirmation is open"):return false
	if not await _hit(modal.confirm_button,"confirm original travel"):return false
	await _finish_travel()
	return true

func _tap_visible_row(scene: Node, content: Node, method: String, args: Array, label: String) -> bool:
	for step: int in 60:
		var button: Control = _button_for(scene,method,args)
		if _touch_visible(button):return await _hit(button,label)
		var clip: Control = _list_clip(content if is_instance_valid(content) else button)
		if clip==null:break
		var from: Vector2 = clip.get_global_transform_with_canvas() * Vector2(clip.size.x*0.45,clip.size.y*0.84)
		var to: Vector2 = clip.get_global_transform_with_canvas() * Vector2(clip.size.x*0.45,clip.size.y*0.11)
		var start: Vector2 = from
		var stop: Vector2 = to
		var above: bool = is_instance_valid(button) and center(button).y < center(clip).y
		# The teleport window mounts only the touched portion of its list.
		# Use its logical row order when the target is outside that portion.
		var teleport: RefCounted = ui.teleport_window()
		if not is_instance_valid(button) and teleport!=null and teleport._content==content and method=="_select" and args.size()==1:
			var target: int = teleport._rows.find_custom(func(entry: Dictionary) -> bool: return str(entry.id)==str(args[0]))
			above = target>=0 and target*teleport._row_height < -teleport._scroll
		if above:
			start = to
			stop = from
		await _swipe(start,stop)
	return check(false,"could not expose the native row "+label)

func _swipe(start: Vector2, stop: Vector2) -> void:
	touch(start,true)
	await process_frame
	drag(stop,stop-start)
	await process_frame
	touch(stop,false)
	await process_frame

func _list_clip(node: Node) -> Control:
	while is_instance_valid(node):
		if node is Control and node.clip_contents:return node
		node=node.get_parent()
	return null

func _touch_visible(button: Control) -> bool:
	if not is_instance_valid(button) or not button.is_visible_in_tree() or not root.get_visible_rect().has_point(center(button)):return false
	var clip: Control = _list_clip(button.get_parent())
	return clip == null or Rect2(Vector2.ZERO,clip.size).has_point(clip.get_global_transform_with_canvas().affine_inverse()*center(button))

func _finish_travel() -> void:
	await frames(4)
	var deadline: int = Time.get_ticks_msec()+65000
	while LOADER.busy(world) and Time.get_ticks_msec()<deadline: await process_frame
	if LOADER.busy(world):
		var renderers: Array = []
		for child: Node in world.get_children():
			if child.has_method("arrival_readiness"):
				renderers.append([str(child.name),child==world.field_renderer,child.get("problem"),child.arrival_readiness()])
		var overlay: Node = get_first_node_in_group(LOADER.GROUP)
		var controller: RefCounted = world._aden_play_controller()
		evidence["pending"] = {"paused":paused,"covered":overlay._show_cover,"operation_us":overlay.operation_usec,
			"arrival_us":overlay.arrival_ready_usec,"source_busy":controller.get("_source_travel_busy"),
			"problem":controller.problem,"transition":controller.last_source_transition(),"renderers":renderers}
	check(not LOADER.busy(world),"travel input finished")
	await frames(4)

func _wallet_and_land() -> Array:
	return [world.gold,int(world.inventory.get("다이아",0)),world.orim_current_land(),FileAccess.get_sha256(world.save_path())]

func _at(land_id: int, bounds: Array) -> bool:
	var arrived: Dictionary = world.orim_current_land()
	if int(arrived.get("land_id",-1)) != land_id or bounds.size()!=4:return false
	var xy: Array = arrived.cell
	return xy[0]>=bounds[0] and xy[1]>=bounds[1] and xy[0]<=bounds[2] and xy[1]<=bounds[3]

func _arrived(label: String, area_id: int, land_id: int) -> void:
	var route: Dictionary = TRAVEL.destination("m523area:"+str(area_id))
	check(int(route.get("land_id",-1))==land_id and _at(land_id,route.get("bounds",[])),"arrived inside the selected source bounds for "+label)
	await _field_works(label)

func _field_works(label: String) -> void:
	var renderer: Node = world.field_renderer
	check(is_instance_valid(renderer) and renderer.is_visible_in_tree() and renderer.arrival_readiness().get("ready",false),label+" ground is ready and visible")
	var before: Vector2 = world.player.global_position
	for direction: Vector2 in [Vector2.RIGHT,Vector2.DOWN,Vector2.LEFT,Vector2.UP]:
		world.player.set_touch_vector(direction)
		for step: int in 9: await physics_frame
		if before.distance_to(world.player.global_position)>3:break
	world.player.set_touch_vector(Vector2.ZERO)
	check(before.distance_to(world.player.global_position)>3 and world.field_map.walkable(world.player.global_position),label+" player can move on the actual field")
