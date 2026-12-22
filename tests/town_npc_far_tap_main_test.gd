extends "res://tests/original_storage_transfer_main_test.gd"
## A town NPC tapped from a distance (user report 2026-12-01 "창고와 아이템
## 매입상인 여전히 안 되고"). On the phone the player taps the 창고지기 or the
## 아이템 매입 상인 from where they stand: the character walks over, and the
## NPC's window must open on arrival, as one tap does in the original client.
## Before, a tap from farther than the interaction distance only walked there
## and nothing opened (a second tap was needed); a tap beside the NPC kept
## opening at once. Actual Main with a real screen touch, the walk on the
## normal path, then the original window (창고 / Store_All with the pack, the
## TWILIGHT windows without it). Everything written under user:// is put back.
const COORD := preload("res://scripts/maps/world_coordinates.gd")
var world: TwilightWorld
var metrics: Dictionary = {}

func run() -> void:
	root.size=Vector2i(2408,1080)
	snapshot_user("user://")
	world=load("res://Main.tscn").instantiate()
	root.add_child(world)
	current_scene=world
	world.save_timer=-100000
	if check(QA.enter_game(world,"기사"),"normal Main entry"):
		await frames(10)
		if world.field_map==null:await _contract_route()
		else:await _route()
	print("TOWN_NPC_FAR_TAP_METRICS ",JSON.stringify(metrics))
	print("TOWN_NPC_FAR_TAP_RESULT ",JSON.stringify({"checks":checks,"failures":failures}))
	world.queue_free()
	await frames()
	restore_user("user://")
	quit(0 if failures.is_empty() else 1)

func _opened(kind: String) -> bool:
	var hud: Node=world.hud
	var controller: Variant=hud.get("original_main_ui_controller")
	if kind=="warehouse":
		if is_instance_valid(controller) and controller.storage_window_is_open():return true
		return str(hud.get("active_section"))=="warehouse" and hud.workspace.visible
	var window: Variant=controller.get("_store_window") if is_instance_valid(controller) else null
	if window!=null and window.is_open():return true
	return str(hud.get("active_section")) in ["sell","npc_shop"] and hud.workspace.visible

func _close_all() -> void:
	var hud: Node=world.hud
	var controller: Variant=hud.get("original_main_ui_controller")
	if is_instance_valid(controller):
		if controller.storage_window_is_open():controller._storage_window.close()
		var window: Variant=controller.get("_store_window")
		if window!=null and window.is_open():window.close()
	hud._close_workspace()
	await frames(3)

## On installed art sample an actual drawn pixel. The former (0,-28) falls
## outside the Aden buyer's mounted body. Keep the synthetic fallback.
func _npc_point(npc: Dictionary) -> Vector2:
	var ground: Vector2=COORD.array_vector(npc.position)
	var testpoint: Vector2=COORD.world_to_screen(root,ground+Vector2(0,-28))
	var controller:Variant=world.get("_current523_aden_play_controller")
	var owner:Variant=controller.get("_town_npc_bodies") if is_instance_valid(controller) else null
	if not is_instance_valid(owner):return testpoint
	var body:Variant=owner.bodies.get(str(npc.id))
	if is_instance_valid(body):
		var preview:Variant=body.get_meta("preview")
		var r:Rect2=preview.displayed_body_bounds()
		for bias:Vector2 in [Vector2(0.5,0.5),Vector2(0.5,0.3),Vector2(0.5,0.65),Vector2(0.4,0.45),Vector2(0.6,0.45)]:
			var actual:Vector2=COORD.world_to_screen(root,r.position+bias*r.size)
			const PICK=preload("res://scripts/input/displayed_body_pick.gd")
			if PICK.preview(preview,actual)!=PICK.HIT:continue
			return actual
	return testpoint

func _far_tap(npc: Dictionary, kind: String, offset: Vector2) -> Dictionary:
	await _close_all()
	var at: Vector2=COORD.array_vector(npc.position)
	var start: Vector2=at+offset
	if world.field_map.has_method("nearest_safe_click_destination"):
		var safe: Vector2=world.field_map.nearest_safe_click_destination(start)
		if safe.is_finite():start=safe
	world.player.global_position=start
	# Placed as the game's own moves do (teleports reset the follow camera);
	# a smoothed camera still on the previous spot drew the NPC off screen
	# or under the HUD after the 20 frames below.
	world.player.camera.reset_smoothing()
	world.player.clear_click_path()
	await frames(20)
	var out: Dictionary={"npc":str(npc.name),"start_distance":start.distance_to(at)}
	var point: Vector2=_npc_point(npc)
	out["point"]=str(point)
	if not root.get_visible_rect().grow(-40).has_point(point):
		out["result"]="npc_offscreen"
		return out
	await tap(point)
	var opened_at: int=-1
	for frame: int in 600:
		await process_frame
		if _opened(kind):opened_at=frame;break
	out["first_tap_opened"]=opened_at>=0
	out["frames"]=opened_at
	out["end_distance"]=world.player.global_position.distance_to(at)
	out["message"]=str(world.hud.message_label.text)
	if opened_at<0:
		await tap(_npc_point(npc))
		await frames(10)
		out["second_tap_opened"]=_opened(kind)
	return out

func _route() -> void:
	var keeper: Dictionary={}
	var buyer: Dictionary={}
	for npc: Dictionary in world.field_map.data.get("npc_spawn",[]):
		var actions: Array=npc.get("source523_actions",[])
		if keeper.is_empty() and "warehouse" in actions:keeper=npc
		if buyer.is_empty() and "buyback" in actions and not "shop" in actions:buyer=npc
	if keeper.is_empty() or buyer.is_empty():
		# No original 523 definitions (CI): two town NPC records with the same
		# fields the original placement writes, beside the player.
		check(not world.has_method("current523_aden_source_active") or not world.current523_aden_source_active(),"only a field without the original NPC placement uses the fixture")
		metrics["fixture"]=true
		var base: Vector2=world.player.global_position
		var spawns: Array=world.field_map.data.get("npc_spawn",[])
		for entry: Array in [["m523npc:qa-keeper","[통합 창고지기] QA",["warehouse"],Vector2(-120,0)],["m523npc:qa-buyer","[아이템 매입 상인] QA",["buyback"],Vector2(120,0)]]:
			var spot: Vector2=base+entry[3]
			spawns.append({"id":entry[0],"name":entry[1],"role":entry[2][0],"source523_earth_object_class_id":23,"source523_actions":entry[2],"position":[spot.x,spot.y]})
		world.field_map.data["npc_spawn"]=spawns
		keeper=spawns[spawns.size()-2]
		buyer=spawns[spawns.size()-1]
	metrics["keeper"]=str(keeper.name)
	metrics["buyer"]=str(buyer.name)
	for pair: Array in [[keeper,"warehouse"],[buyer,"store"]]:
		for offset: Vector2 in [Vector2(40,0),Vector2(260,0),Vector2(-150,140)]:
			var result: Dictionary=await _far_tap(pair[0],pair[1],offset)
			metrics["%s %s" % [pair[1],str(offset)]]=result
			if result.get("result","")=="npc_offscreen":continue
			check(result.get("first_tap_opened",false),"%s: one tap from %d px opens its window on arrival %s" % [str(pair[0].name),int(result.start_distance),str(result)])
	# A tap elsewhere after the NPC tap cancels the visit (no window later).
	await _close_all()
	var at: Vector2=COORD.array_vector(keeper.position)
	var start: Vector2=world.field_map.nearest_safe_click_destination(at+Vector2(260,0)) if world.field_map.has_method("nearest_safe_click_destination") else at+Vector2(260,0)
	world.player.global_position=start
	# Placed as the game's own moves do (teleports reset the follow camera);
	# a smoothed camera still on the previous spot drew the NPC off screen
	# or under the HUD after the 20 frames below.
	world.player.camera.reset_smoothing()
	world.player.clear_click_path()
	await frames(20)
	# The walk waits while both taps are made: at 100 ms a frame the player
	# already stood beside the NPC, with its window rightly open, before the
	# second tap.
	world.player.set_physics_process(false)
	await tap(_npc_point(keeper))
	await frames(2)
	check(world.town_npc_visit==str(keeper.id) and not _opened("warehouse"),"the NPC tap started the visit")
	var away: Vector2=COORD.world_to_screen(root,start+Vector2(60,60))
	await tap(away)
	check(world.town_npc_visit.is_empty(),"the other tap drops the visit")
	world.player.set_physics_process(true)
	for frame: int in 300:await process_frame
	check(not _opened("warehouse"),"another tap after the NPC tap cancels the visit")

## No field (CI without the original pack): the visit's arrival step on a
## fixture field (a fixture field has no walk grid, so the tap -> walk part
## runs on the pack route). Walking keeps the visit, the arrival beside the
## NPC opens its window, a walk that stops away drops it.
func _contract_route() -> void:
	metrics["fixture"]="no field"
	world.set_process(false)
	world.field_population.set_process(false)
	world.player.set_physics_process(false)
	world.field_map=PlayableField.new()
	var at: Vector2=world.player.global_position
	world.field_map.data={"npc_spawn":[{"id":"m523npc:qa-keeper","name":"[통합 창고지기] QA","role":"warehouse","source523_earth_object_class_id":23,"source523_actions":["warehouse"],"position":[at.x,at.y]}]}
	var npc: Dictionary=world.field_map.data.npc_spawn[0]
	var text: String=FileAccess.get_file_as_string("res://scripts/world.gd")
	check(text.contains("town_npc_visit=str(npc.id)") and text.contains("if not town_npc_visit.is_empty(): _tick_town_npc_visit()"),"a far town NPC tap keeps the visit and the frame checks it")
	world.player.global_position=at+Vector2(260,0)
	world.town_npc_visit=str(npc.id)
	world.player.click_path=PackedVector2Array([at])
	world._tick_town_npc_visit()
	check(world.town_npc_visit==str(npc.id) and not _opened("warehouse"),"still walking: the visit waits, nothing opens")
	world.player.global_position=at+Vector2(30,0)
	world._tick_town_npc_visit()
	check(world.town_npc_visit.is_empty() and _opened("warehouse"),"arrival opens the NPC's window")
	await _close_all()
	world.player.global_position=at+Vector2(260,0)
	world.town_npc_visit=str(npc.id)
	world.player.click_path=PackedVector2Array()
	world._tick_town_npc_visit()
	check(world.town_npc_visit.is_empty() and not _opened("warehouse"),"a walk that stops away drops the visit")
	world.player.click_path=PackedVector2Array()
	world.field_map=null
