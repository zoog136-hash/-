extends SceneTree
## The original 523 제작 결과 stamp (Fx_Production_Result) plays where the
## client authors it: inside each Production_Result_List row at its Fx_Point
## (row (418, 36), ProjectNode_1, authored hidden), not as a separate copy at
## the window centre. Checked in actual Main with the private UI pack
## (--source523-pack): the stamp holder is the row's own Fx_Point at the
## authored offset, it is shown and playing the outcome clip, and nothing
## else of the stamp sits at the window centre. With a GL display (not
## headless) the drawn pixels are compared with the stamp shown and hidden:
## they change around Fx_Point and not at the centre.
const QA=preload("res://tests/qa_class_selection.gd")
const PRESENCE=preload("res://tests/pack_presence.gd")
const WINDOW=preload("res://scripts/ui/original_ui/source_main_craft_result_window.gd")
## Production_Result_List Fx_Point (Cocos, row space; y up).
const FX_POINT=Vector2(418.0,36.0)
const SLOT_POINT=Vector2(38.8025016784668,35.9936981201172)
var checks: int=0
var failures: Array[String]=[]
var evidence: Dictionary={}

func check(ok: bool, label: String) -> void:
	checks+=1
	if not ok:
		failures.append(label)
		printerr("CRAFT_STAMP_FAIL: ",label)

func _initialize() -> void: call_deferred("run")

func frames(count: int) -> void:
	for i: int in range(count):await process_frame

func luminance_sum(image: Image, centre: Vector2, half: int) -> float:
	var total: float=0.0
	for y: int in range(maxi(0,int(centre.y)-half),mini(image.get_height(),int(centre.y)+half)):
		for x: int in range(maxi(0,int(centre.x)-half),mini(image.get_width(),int(centre.x)+half)):
			var c: Color=image.get_pixel(x,y)
			total+=c.r+c.g+c.b
	return total

func shot() -> Image:
	await RenderingServer.frame_post_draw
	return root.get_texture().get_image()

func run() -> void:
	# The dummy renderer otherwise uses a 64x64 root for the distance check.
	if DisplayServer.get_name()=="headless":root.size=Vector2i(1280,720)
	# Pack-free: the stamp is played at the row's Fx_Point, not as a centre copy.
	var source: String=FileAccess.get_file_as_string("res://scripts/ui/original_ui/source_main_craft_result_window.gd")
	check(source.contains('const STAMP="Fx_Point/ProjectNode_1"') and source.contains('"host":"row"') and not source.contains('"Fx_Point":{"exclude":true}'),"the result stamp plays at the row's authored Fx_Point")
	var world: Node=load("res://Main.tscn").instantiate()
	root.add_child(world)
	check(QA.enter_game(world),"actual Main entry")
	await QA.wait_for_aden_source(self,world)
	world.save_timer=-100000
	world.max_hp=999999;world.hp=999999
	world.death_recovery.state=world.death_recovery.fresh()
	var controller: Object=world.hud.original_main_ui_controller
	var opened: Dictionary=controller.try_open_feature_window("craft_result",[{"name":"체력 회복제","quantity":3,"batch":3,"label":"","item_class_id":233}]) if controller!=null else {}
	var window: Object=controller.feature_window("craft_result") if controller!=null else null
	if window==null or not opened.get("ok",opened.get("handled",false)):
		print("CRAFT_STAMP_RESULT ",JSON.stringify(PRESENCE.partial({"checks":checks,"failures":failures,"mounted":false},false,"original 제작 결과 window")))
		quit(0 if failures.is_empty() else 1)
		return
	await frames(2)
	var result: Dictionary=window.last_result.get("filled",{})
	check(str(result.get("effect_clip",""))=="Fx_Active_Success" and str(result.get("effect_host",""))=="row","a produced craft plays the success clip in its result row (%s)" % str(result))
	var rows: Array=[window.stamp_row] if is_instance_valid(window.stamp_row) else []
	var holders: Array=[window.stamp_node] if is_instance_valid(window.stamp_node) else []
	check(rows.size()==1 and holders.size()==1,"the stamp plays on a result row")
	if rows.size()==1 and holders.size()==1:
		var row: Node2D=rows[0]
		var stamp: Node2D=holders[0]
		check(row.is_ancestor_of(stamp),"the stamp is inside the result row")
		# The source row starts hidden during its opening clip.
		for i in 90:
			if stamp.is_visible_in_tree():break
			await process_frame
		check(stamp.is_visible_in_tree(),"the stamp is shown during its source animation")
		# Row-local position of the stamp origin, back in Cocos y-up space.
		# Against the row's own Production_Slot (authored (38.80, 35.99)): the
		# row node's origin is not the member origin.
		var slot: Node2D=row.find_child("Production_Slot",true,false) as Node2D
		check(stamp.name=="ProjectNode_1" and "/Fx_Point/" in str(row.get_path_to(stamp)),"the stamp is the row's Fx_Point/ProjectNode_1 (%s)" % str(row.get_path_to(stamp)))
		check(slot!=null,"the row's Production_Slot is found")
		if slot!=null:
			var delta: Vector2=row.get_global_transform().affine_inverse()*stamp.get_global_transform().origin-row.get_global_transform().affine_inverse()*slot.get_global_transform().origin
			var authored: Vector2=Vector2(delta.x,-delta.y)
			evidence["stamp_from_slot"]=[snappedf(authored.x,0.01),snappedf(authored.y,0.01)]
			check(authored.distance_to(FX_POINT-SLOT_POINT)<0.5,"the stamp sits at Fx_Point (418, 36) relative to Production_Slot (38.80, 35.99): %s" % str(authored))
		var screen: Vector2=(root.get_final_transform()*stamp.get_global_transform_with_canvas()).origin
		var centre: Vector2=Vector2(root.size)/2.0
		evidence["stamp_screen"]=[snappedf(screen.x,0.1),snappedf(screen.y,0.1)]
		check(screen.distance_to(centre)>100.0,"the stamp is not at the window centre (stamp %s, centre %s)" % [str(screen),str(centre)])
		if DisplayServer.get_name()!="headless":
			# Mid-clip: the stamp drawn at Fx_Point, nothing of it at the centre.
			var at_point:=0.0
			var at_centre:=0.0
			var shown: Image
			# Pause only the rendered scene between captures. Otherwise the
			# opening flash changes across the entire window. Letterbox
			# margins are not part of the viewport texture.
			var consumed:=0
			for sample in [3,10,20,31,45,59,75]:
				await frames(sample-consumed)
				consumed=sample
				var mode=window._scene.process_mode
				window._scene.process_mode=Node.PROCESS_MODE_DISABLED
				shown=await shot()
				var centre_px:=Vector2(shown.get_size())*0.5
				var raw: Vector2=stamp.get_global_transform_with_canvas().origin
				var scale=Vector2(shown.get_size())/root.get_visible_rect().size
				screen=raw*scale
				var was=stamp.is_visible_in_tree()
				stamp.hide()
				var hidden:Image=await shot()
				stamp.show()
				window._scene.process_mode=mode
				at_point=absf(luminance_sum(shown,screen,40)-luminance_sum(hidden,screen,40)) if was else 0.0
				at_centre=absf(luminance_sum(shown,centre_px,40)-luminance_sum(hidden,centre_px,40))
				if was and at_point>5: break
			evidence["pixel_change_at_point"]=snappedf(at_point,0.01)
			evidence["pixel_change_at_centre"]=snappedf(at_centre,0.01)
			check(at_point>5.0,"the stamp draws pixels around Fx_Point (%f)" % at_point)
			check(at_centre<1.0,"the stamp draws nothing at the window centre (%f)" % at_centre)
			if OS.get_environment("CRAFT_STAMP_OUTPUT")!="":shown.save_png(OS.get_environment("CRAFT_STAMP_OUTPUT"))
	# Production_Result's own opening clip animates Fx_Active (the flash).
	check(str(window.opening_clip)=="Fx_Fade_Active","the layout plays its Fx_Fade_Active opening clip")
	if DisplayServer.get_name()!="headless":
		var centre_px: Vector2=Vector2(root.size)/2.0
		controller.close_feature_windows("")
		await frames(2)
		controller.try_open_feature_window("craft_result",[{"name":"체력 회복제","quantity":3,"batch":3,"label":"","item_class_id":233}])
		await frames(3)
		var early: float=luminance_sum(await shot(),centre_px,60)
		await frames(150)
		var settled: Image=await shot()
		var late: float=luminance_sum(settled,centre_px,60)
		var flash: Node2D=controller.feature_window("craft_result")._scene.find_child("Fx_Active",true,false) as Node2D
		if flash!=null:flash.hide()
		var without: float=luminance_sum(await shot(),centre_px,60)
		if flash!=null:flash.show()
		evidence["flash_centre_early"]=snappedf(early,0.1)
		evidence["flash_centre_late"]=snappedf(late,0.1)
		evidence["flash_centre_hidden"]=snappedf(without,0.1)
		check(flash!=null,"Fx_Active is part of the window")
		# The clip opens on its authored fade (the window starts dark).
		check(absf(early-late)>50.0,"Fx_Fade_Active animates the opening (centre %f at frame 3, %f settled)" % [early,late])
		check(absf(late-without)<5.0,"after Fx_Fade_Active the flash no longer covers the window (%f vs %f hidden)" % [late,without])
	# A craft that produced nothing has no row: its stamp stays on the window.
	controller.close_feature_windows("")
	await frames(2)
	controller.try_open_feature_window("craft_result",[{"name":"체력 회복제","quantity":0,"batch":1,"label":"실패","item_class_id":233}])
	await frames(2)
	var failed: Dictionary=controller.feature_window("craft_result").last_result.get("filled",{})
	check(str(failed.get("effect_clip",""))=="Fx_Active_Fail" and str(failed.get("effect_host",""))=="window","a craft with no product plays the fail clip on the window (%s)" % str(failed))
	print("CRAFT_STAMP_RESULT ",JSON.stringify(PRESENCE.partial({"checks":checks,"failures":failures,"mounted":true,"evidence":evidence},DisplayServer.get_name()!="headless","GL pixel comparison","a GL display (xvfb-run)")))
	world.queue_free();await process_frame
	quit(0 if failures.is_empty() else 1)
