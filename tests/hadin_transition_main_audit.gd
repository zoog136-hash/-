extends "res://tests/original_map_travel_main_audit.gd"
## Original Main travel and process pressure audit on a rendering display.
## Requires an isolated profile, verified 523 definitions, UI49 and source terrain.
const COORDS = preload("res://scripts/maps/world_coordinates.gd")
const HADIN_PROFILE := "TWILIGHT_HADIN_MAIN_AUDIT"
var trips: Array[Dictionary] = []

func run() -> void:
	if OS.get_environment(HADIN_PROFILE) != "1" or OS.get_environment("XDG_DATA_HOME").is_empty() or FileAccess.file_exists("user://twilight_v20_save.json") or DisplayServer.get_name() == "headless":
		printerr("Hadin travel audit requires its own fresh original-pack profile and a rendering display")
		quit(2)
		return
	root.size = Vector2i(960,432)
	Engine.max_fps = 60
	preload("res://scripts/boot/build_flags.gd").release_screens_preview = true
	if await _enter_main():
		world.level = 90
		world.gold = 5000000
		world.inventory["다이아"] = 100
		world.mark_ownership_changed()
		check(world._save_game(true) == OK,"save the isolated test funds")
		if "--from-map" in OS.get_cmdline_user_args(): await _exercise_world_map_tab()
		else: await _exercise_hadin()
	elif is_instance_valid(world):
		evidence["startup"] = [world.loading_readiness(),world.current523_aden_play_problem]
	if is_instance_valid(world): world.queue_free()
	await frames()
	print("HADIN_TRANSITION_RESULT ",JSON.stringify({"checks":checks,"failures":failures,"trips":trips,"evidence":evidence}))
	quit(0 if failures.is_empty() else 1)

func _exercise_world_map_tab() -> void:
	var initial: Array = _wallet_and_land()
	# A cold Main may still be filling the source camera. Establish a
	# visible departure before measuring what a refused trip retains.
	# Do not add any wait to the assertions after the transaction.
	var initial_view: Node = world.field_renderer
	var deadline: int = Time.get_ticks_msec()+20000
	while is_instance_valid(initial_view) and Time.get_ticks_msec()<deadline:
		var status: Dictionary = initial_view.arrival_readiness()
		if status.get("ready",false) or status.get("failed",false): break
		await process_frame
	if not check(is_instance_valid(initial_view) and initial_view==world.field_renderer and initial_view.is_visible_in_tree() and initial_view.arrival_readiness().get("ready",false),"source ground initially visible"): return
	var minimap: Control = world.field_minimap
	await tap(minimap.get_global_transform_with_canvas() * world.field_minimap.area.get_center())
	var map: Node = ui.get("_world_map")
	if not check(is_instance_valid(map) and map.is_open(),"touching the minimap opens the original world map"): return
	var source_map: Node2D = map.get("_scene")
	var map_tab: Control = _button_for(source_map,"open_hadin_from_map",[])
	if not await _hit(map_tab,"original 하딘의 텔레포트 map tab"): return
	var window: RefCounted = ui.teleport_window()
	if not check(window!=null and window.is_open() and not source_map.visible,"the original Hadin pane covers the existing world map"): return
	check(not window._rows.is_empty() and window._rows.all(func(row: Dictionary) -> bool:return int(row.currency_id)==TRAVEL.GEM or not window.marked_areas().has(str(row.id))),"the map's Hadin tab lists the original diamond destinations and the places without a marker")
	check(window.selected().is_empty() and not LOADER.busy(world) and _wallet_and_land()==initial,"opening the list neither selects a landing nor starts a move or spends currency")
	var back := InputEventKey.new()
	back.keycode=KEY_ESCAPE
	back.pressed=true
	root.push_input(back,true)
	await frames()
	check(not window.is_open() and map.get("_scene")==source_map and source_map.visible and _wallet_and_land()==initial,"Back restores the same map and wallet")
	if not await _hit(map_tab,"reopen the original Hadin tab"): return
	world.equipment_collections.test_save_writer = func(_path: String,_body: Dictionary) -> Error: return ERR_CANT_CREATE
	await _pay_at_hadin(913,true)
	world.equipment_collections.test_save_writer = Callable()
	if not check(window.is_open(),"a save refusal leaves the Hadin selection open for retry"): return
	await _pay_at_hadin(913)
	check(not window.is_open() and not ui.world_map_is_open(),"successful travel closes the map and Hadin pane")

func _exercise_hadin() -> void:
	var cases: Array[int] = [913,913,873,853,962]
	if "--one-trip" in OS.get_cmdline_user_args(): cases = [913]
	if "--withheld-terrain" in OS.get_cmdline_user_args():
		if await _tap_placed_teleporter(): await _pay_at_hadin(873,false,true)
		return
	for id: int in cases:
		if not await _tap_placed_teleporter(): return
		await _pay_at_hadin(id)
		if id != 962 and int(world.orim_current_land().get("land_id",-1)) >= 0:
			if await _teleport_area(20): await _arrived("Giran return",20,4)
	if "--one-trip" in OS.get_cmdline_user_args(): return
	if not await _tap_placed_teleporter(): return
	world.equipment_collections.test_save_writer = func(_path: String,_body: Dictionary) -> Error: return ERR_CANT_CREATE
	await _pay_at_hadin(873,true)
	world.equipment_collections.test_save_writer = Callable()

func _tap_placed_teleporter() -> bool:
	if ui.teleport_window_is_open(): ui.close_teleport_window()
	var origin: Vector2 = world.player.global_position
	var pick: Dictionary = {}
	var nearest: float = INF
	for npc: Dictionary in world.field_map.data.get("npc_spawn",[]):
		var npc_actions: Array = npc.get("source523_actions",[])
		if "teleport" not in npc_actions or "shop" in npc_actions or "warehouse" in npc_actions: continue
		var point: Vector2 = COORDS.array_vector(npc.position)
		var distance: float = origin.distance_to(point)
		if distance < nearest:
			pick=npc
			nearest=distance
	if not check(not pick.is_empty(),"a verified placed teleporter is near the player"): return false
	var feet: Vector2 = COORDS.array_vector(pick.position)
	var point: Vector2 = COORDS.world_to_screen(root,feet+Vector2(0,-20))
	# Position only the isolated player on confirmed ground. The placed
	# NPC, target recognition and opening gesture are the production path.
	if not root.get_visible_rect().grow(-20).has_point(point) or nearest > 190.0:
		for offset: Vector2 in [Vector2(-36,0),Vector2(36,0),Vector2(0,36),Vector2(0,-36)]:
			if not world.field_map.point_clear(feet+offset,4.0): continue
			world.player.global_position=feet+offset
			world.player.camera.reset_smoothing()
			world.player.camera.force_update_scroll()
			await frames(5)
			point=COORDS.world_to_screen(root,feet+Vector2(0,-20))
			if root.get_visible_rect().grow(-20).has_point(point): break
	evidence["teleporter"] = {"id":pick.id,"name":pick.name,"distance":world.player.global_position.distance_to(feet),"screen":str(point)}
	if not check(root.get_visible_rect().grow(-20).has_point(point),"the placed teleporter is in the viewport"): return false
	var began: int = Time.get_ticks_usec()
	await tap(point)
	var deadline: int = Time.get_ticks_msec()+18000
	while not ui.teleport_window_is_open() and Time.get_ticks_msec()<deadline: await process_frame
	if not check(ui.teleport_window_is_open(),"raw town NPC tap opens the authored Hadin window"): return false
	await RenderingServer.frame_post_draw
	var window: RefCounted = ui.teleport_window()
	var mounted: int = window._content.get_child_count()
	var listed: int = window.last_result.destinations
	check(listed==137 and mounted>0 and mounted<=12,"the original list keeps all destinations with only visible rows mounted")
	print("HADIN_OPEN ",JSON.stringify({"usec":Time.get_ticks_usec()-began,"npc":pick.id,"listed":listed,"mounted":mounted,"pressure":_pressure()}))
	return true

func _pay_at_hadin(id: int, forced_save_failure: bool = false, withheld_terrain: bool = false) -> void:
	var window: RefCounted = ui.teleport_window()
	if not await _tap_visible_row(window._scene,window._content,"_select",["m523area:"+str(id)],"Hadin "+str(id)): return
	if not check(window.selected()=="m523area:"+str(id),"Hadin selects the exact tapped ID"): return
	var button: Control = _button_for(window._scene,"_teleport_input",[])
	if not check(_touch_visible(button),"the actual 이동하기 button is presented"): return
	var stable: Array = _wallet_and_land()
	var departure: Node = world.field_renderer
	var offscreen_before: int = _offscreen_departure_blocks(departure)
	var offscreen_while_staging: int = -1
	var pre: Dictionary = _pressure()
	var peak: Dictionary = pre.duplicate()
	var destination: Dictionary = TRAVEL.destination(window.selected())
	var touch_point: Vector2 = center(button)
	var clicked: int = Time.get_ticks_usec()
	var pending_frames: int = 0
	var deadline: int = Time.get_ticks_msec()+65000
	touch(touch_point,true)
	await process_frame
	touch(touch_point,false)
	if "--repeat-click" in OS.get_cmdline_user_args():
		touch(touch_point,true)
		touch(touch_point,false)
	while LOADER.busy(world) and Time.get_ticks_msec()<deadline:
		var sample: Dictionary = _pressure()
		for counter: String in sample:
			peak[counter] = maxi(int(peak[counter]),int(sample[counter]))
		if sample.renderers > 1 and is_instance_valid(departure) and not departure.is_queued_for_deletion():
			offscreen_while_staging = maxi(offscreen_while_staging,_offscreen_departure_blocks(departure))
		pending_frames+=1
		await process_frame
	check(not LOADER.busy(world),"input unfreezes after the transition")
	await RenderingServer.frame_post_draw
	var input_restored_usec: int = Time.get_ticks_usec()-clicked
	await frames(4)
	var after: Array = _wallet_and_land()
	var end: Dictionary = _pressure()
	if not "--measure-departure-baseline" in OS.get_cmdline_user_args():
		if id == 962 or withheld_terrain:
			check(offscreen_while_staging == -1,"an ineligible destination never allocates a second renderer")
		else:
			check(offscreen_while_staging == 0,"the departing renderer keeps only visible blocks while preparing the destination")
	if id == 962 or forced_save_failure or withheld_terrain:
		check(after==stable,"a refused trip keeps position, currencies and save")
		if withheld_terrain: check(_message_on_screen().contains("지형 자료"),"missing original terrain has its own refusal")
		if forced_save_failure:
			check(is_instance_valid(departure) and world.field_renderer == departure,"save refusal keeps the original renderer")
			await _field_works("original field after save refusal")
	else:
		check(int(after[1])==int(stable[1])-int(destination.price) and after[0]==stable[0],"the original amount is charged once")
		await _arrived("Hadin "+str(id),id,int(destination.land_id))
	var row: Dictionary = {"area_id":id,"forced_save_failure":forced_save_failure,"position":after[2],"gem_delta":after[1]-stable[1],
		"notice":_message_on_screen(),"before":pre,"peak_pending":peak,"after":end,"pending_frames":pending_frames,"input_restored_usec":input_restored_usec,
		"offscreen_departure_before":offscreen_before,"offscreen_departure_while_staging":offscreen_while_staging}
	trips.append(row)
	print("HADIN_TRIP ",JSON.stringify(row))

func _offscreen_departure_blocks(renderer: Node) -> int:
	var screen: Rect2 = renderer._view_rect()
	var count: int = 0
	for cell: Vector2i in renderer._blocks:
		if not renderer._block_rect(cell).intersects(screen): count += 1
	return count

func _pressure() -> Dictionary:
	var atlas_refs: int = 0
	var renderers: int = 0
	for child: Node in world.get_children():
		if child.has_method("arrival_readiness"):
			renderers+=1
			var atlases: Variant = child.get("_frame_atlases")
			if atlases is Dictionary: atlas_refs+=atlases.size()
	return {"nodes":int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)),
		"tile_atlas_refs":atlas_refs,"renderers":renderers,"static_kib":int(OS.get_static_memory_usage()/1024),
		"video_kib":int(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TEXTURE_MEM_USED)/1024)}
