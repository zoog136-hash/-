extends SceneTree
## Captures the original card result windows in the real Main (presentation
## only: the reveal of an already decided result; no grant, debit or save):
## a five-card 카드 뽑기 result (BM_Gacha) with one card of each listed grade,
## opened, and a 합성 결과 (Change_Fusion_All) for one card of each grade.
## Writes PNGs to CARD_GRADE_OUTPUT and prints the name binding of each cell.
## Run under xvfb with a GL renderer and the original pack.
const QA=preload("res://tests/qa_class_selection.gd")
const RULES=preload("res://scripts/card_draw_fusion.gd")
const GRADES: Array[String]=["일반","희귀","영웅","전설","신화"]

func _initialize() -> void: call_deferred("run")

func shot(name: String) -> void:
	await process_frame
	await RenderingServer.frame_post_draw
	var dir: String=OS.get_environment("CARD_GRADE_OUTPUT")
	root.get_texture().get_image().save_png(dir.path_join(name+".png"))

func settle(frames: int) -> void:
	for i: int in range(frames): await process_frame

func run() -> void:
	root.size=Vector2i(1280,720)
	# CARD_GRADE_PHONE=1: the Android blend path (no screen copy), as on the phone.
	if OS.get_environment("CARD_GRADE_PHONE")=="1":
		preload("res://scripts/ui/original_ui/source_blend.gd").screen_copy_available=false
		preload("res://scripts/animation/source_sp2_compositor.gd").screen_copy_available=false
	var settle_frames: int=int(OS.get_environment("CARD_GRADE_SETTLE")) if OS.get_environment("CARD_GRADE_SETTLE").is_valid_int() else 240
	var world: Node=load("res://Main.tscn").instantiate()
	root.add_child(world)
	if not QA.enter_game(world): print("CARD_GRADE_FAIL enter");quit(1);return
	# Test-only HP reserve: the windows are captured on a living player.
	world.max_hp=999999;world.hp=999999
	await QA.wait_for_aden_source(self,world)
	world.max_hp=999999;world.hp=999999
	world.death_recovery.state=world.death_recovery.fresh()
	var overlay: Variant=world.death_recovery.get("death_overlay")
	if overlay is Node and is_instance_valid(overlay):(overlay as Node).queue_free()
	world.save_timer=-100000
	# A quiet field: nothing attacks the player while the windows are shown.
	world.field_population.set_process(false)
	world._clear_monsters();world._clear_drops()
	await settle(200)
	var category: String="변신"
	var by_grade: Dictionary={}
	for record: Variant in world.hud.catalog_data.get(category,[]):
		if record is Dictionary and int(record.get("source_card_id",0))>0 and not by_grade.has(str(record.get("grade",""))):
			by_grade[str(record.grade)]=record
	var picked: Array=[]
	for grade: String in GRADES:
		if by_grade.has(grade): picked.append(by_grade[grade])
	print("CARD_GRADE_SETUP ",JSON.stringify(picked.map(func(r: Dictionary) -> Array: return [r.get("name"),r.get("grade"),r.get("source_grade_id")])))
	var controller: Object=world.hud.original_main_ui_controller
	# 1. 카드 뽑기 result, every card opened.
	var results: Array=[]
	for record: Dictionary in picked: results.append({"id":RULES.card_id(record),"name":record.name,"grade":record.grade})
	world.hud.present_card_reveal(category,{"ok":true,"results":results,"title":"캡처"},false)
	await settle(30)
	var gacha: Object=controller.feature_window("card_gacha_result")
	if gacha!=null and gacha.is_open():
		gacha.open_all()
		await settle(settle_frames)
		report(gacha,"gacha")
		await shot("gacha_all_open")
		gacha._close_requested()
	await settle(60)
	if is_instance_valid(world.hud.card_reveal_stage): print("CARD_GRADE_NOTE reveal still busy")
	# 1a. The TWILIGHT CardRevealStage fallback with the same eleven cards
	# (what present_card_reveal shows when the original window cannot open).
	if OS.get_environment("CARD_GRADE_OLD")=="1":
		var views: Array[Dictionary]=[]
		var by_id: Dictionary={}
		for record: Variant in world.hud.catalog_data.get(category,[]):
			if record is Dictionary:by_id[RULES.card_id(record)]=record
		for index: int in range(11):
			var record: Dictionary=picked[index%picked.size()]
			views.append((by_id.get(RULES.card_id(record),{}) as Dictionary).merged({"id":RULES.card_id(record),"name":record.name,"grade":record.grade},true))
		var stage: Control=world.hud._new_card_reveal_stage()
		var none: Array[Texture2D]=[]
		stage.present(views,none,category,false,false,[],world.hud.original_main_ui_controller.get("_pack"))
		await settle(settle_frames)
		await shot("old_stage")
		stage.close_reveal()
		await settle(60)
	# 1b. A ten-card pack with its bonus card (Nd_CardSet + Card_10), as the
	# phone report: shown sealed, then every card opened.
	if OS.get_environment("CARD_GRADE_TEN")=="1":
		var ten: Array=[]
		for index: int in range(11):
			var record: Dictionary=picked[index%picked.size()]
			var row: Dictionary={"id":RULES.card_id(record),"name":record.name,"grade":record.grade}
			if index==10:row["bonus"]=true
			ten.append(row)
		world.hud.present_card_reveal(category,{"ok":true,"results":ten,"title":"10+1"},false)
		await settle(90)
		await shot("ten_sealed")
		var pack_window: Object=controller.feature_window("card_gacha_result")
		if pack_window!=null and pack_window.is_open():
			pack_window.open_all()
			await settle(settle_frames)
			layer_report(pack_window,"ten")
			await shot("ten_open")
			pack_window._close_requested()
		await settle(60)
	# 2. 합성 결과, one card per grade.
	for record: Dictionary in picked:
		var awarded: Dictionary={"ok":true,"success":true,"result":{"id":RULES.card_id(record),"name":record.name,"grade":record.grade}}
		world.hud.present_card_reveal(category,awarded,true)
		await settle(30)
		var fusion: Object=controller.feature_window("fusion_result")
		if fusion!=null and fusion.is_open():
			fusion._card(0)
			await settle(settle_frames)
			report(fusion,"fusion_"+str(record.grade))
			await shot("fusion_"+str(record.grade))
			controller.close_feature_windows("")
		await settle(60)
	# 3. The card list (변신 카드 목록, Change_Card_A cells) and 카드 교체.
	if OS.get_environment("CARD_GRADE_LISTS")=="1":
		# Test-only, in memory (no save): own the picked cards so the list shows them.
		for record: Dictionary in picked:
			world.card_draw_fusion.owned[category][RULES.card_id(record)]=true
		world._publish_card_collection_state()
		var listed: Dictionary=controller.try_open_change_window(category)
		print("CARD_GRADE_LIST change ",str(listed).left(200))
		await settle(settle_frames)
		await shot("change_window")
		controller.close_change_window()
		await settle(30)
		var swap: Dictionary=controller.try_open_feature_window("card_change")
		print("CARD_GRADE_LIST card_change ",str(swap).left(200))
		await settle(settle_frames)
		await shot("card_change")
		controller.close_feature_windows("")
	print("CARD_GRADE_DONE")
	world.queue_free();await process_frame
	quit(0)

## The colour each shown Text_Card_Name node was built with.
func report(window: Object, label: String) -> void:
	var rows: Array=[]
	var scene: Variant=window.get("_scene")
	if not scene is Node: return
	for node: Node in (scene as Node).find_children("Text_Card_Name","",true,false):
		if node.is_visible_in_tree(): rows.append(node.get_meta("source_rgba",[]))
	print("CARD_GRADE_NAMES ",label," ",JSON.stringify(rows))

## Per opened cell: the grade face scene and whether its Sp_Card frame and
## Img_Bg have a texture and are visible in the tree.
func layer_report(window: Object, label: String) -> void:
	var scene: Variant=window.get("_scene")
	if not scene is Node: return
	var rows: Array=[]
	for face: Node in (scene as Node).find_children("SourceAwardFace","",true,false):
		var row: Dictionary={"face_visible":face.is_visible_in_tree(),"member":str(face.get("source_member"))}
		for node: Node in face.find_children("Sp_Card_*","",true,false):
			var sprite: Variant=node.get_meta("source_sprite") if node.has_meta("source_sprite") else null
			row["frame"]=[node.name,node.is_visible_in_tree(),sprite is Node and (sprite as Node).get("texture")!=null]
		for node: Node in face.find_children("Img_Bg","",true,false):row["bg_visible"]=node.is_visible_in_tree()
		rows.append(row)
	print("CARD_GRADE_LAYERS ",label," ",JSON.stringify(rows))
