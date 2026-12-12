extends "res://tests/source_card_fusion_review_main_test.gd"
## Installed definitions, images and UI with a fresh desktop Main save.
const INVENTORY = preload("res://scripts/loot/patch523_item_inventory.gd")
const STACK = preload("res://scripts/loot/current523_native_stack.gd")
const CASH = preload("res://scripts/shop/source523_cash_packages.gd")
const DROPS = preload("res://scripts/loot/patch523_monster_drops.gd")
const PORTRAITS = preload("res://scripts/ui/source_card_presentation.gd")
const FALLBACK_REVEAL = preload("res://scripts/ui/option_awakening_reveal.gd")
const KNIGHT_PACK: int = 176972

func run() -> void:
	if OS.get_environment("TWILIGHT_CARD_WORKFLOWS_QA")!="1" or OS.get_environment("XDG_DATA_HOME").is_empty() or FileAccess.file_exists("user://twilight_v20_save.json"):
		quit(2)
		return
	root.size=Vector2i(1280,720)
	var w: Node=load("res://Main.tscn").instantiate()
	w.set_script(FusionReviewWorld)
	root.add_child(w)
	current_scene=w
	w.set_process(false)
	if check(QA.enter_game(w,"기사"),"installed Main enters gameplay as a knight"):
		for wait_frame in 220:
			if is_instance_valid(w.hud.original_main_ui_controller) and w.loading_readiness().get("ready",false):break
			await process_frame
		for wait_frame in 10:await process_frame
		await settle()
		w.player.set_physics_process(false)
		w.field_population.set_process(false)
		w._clear_monsters()
		w._clear_drops()
		w.save_timer=-100000
		await clan_creation(w)
		for category: String in CARDS.CATEGORIES:
			await fusion_category(w,category)
		await skill_draw(w)
		await awakening_portraits(w)

	w.hud._close_workspace()
	await settle()
	w.queue_free()
	await settle()
	print("SOURCE_CARD_WORKFLOWS_MAIN_RESULT ",JSON.stringify({"checks":_checks,"failures":_errors}))
	quit(0 if _errors.is_empty() else 1)

func clan_creation(w: Node) -> void:
	w.level=45
	w.gold=500000
	w.hud.open_clan523()
	await settle()
	var ui: Node=w.hud.original_main_ui_controller
	if not check(ui.clan_window_is_open(),"authored clan window opens"):return
	var page: RefCounted=ui.clan_window()
	var editor: LineEdit=page._name_editor
	await _tap(editor)
	check(editor.has_focus(),"touch focuses the original name field")
	for glyph: int in [KEY_T, KEY_W, KEY_L]:
		var event := InputEventKey.new()
		event.pressed=true
		event.keycode=glyph
		event.unicode=glyph
		root.push_input(event,true)
	check(editor.text=="TWL","the focused editor accepts a name")
	var button: Dictionary=TREE.locate(page._scene,page._last_out,"Clan_Tab_Foundation/Btn_Foundation")
	if not check(button.get("ok",false),"authored create button is mounted"):return
	await _tap(_hit(button.player.source_nodes[button.offset]))
	var data: Dictionary=JSON.parse_string(FileAccess.get_file_as_string(w.save_path()))
	check(w.clan523.has_clan() and w.gold==400000 and data.get("clan523",{}).get("name")=="TWL" and data.get("gold")==400000,
		"the focused name field permits one real touch, one debit and a persisted clan")
	w.hud._close_workspace()
	await settle()
	w.hud.open_clan523()
	check(ui.clan_window().last_result.get("joined",false) and w.gold==400000,"reopening shows the clan without charging again")
	w.hud._close_workspace()
	await settle()

func skill_draw(w: Node) -> void:
	w.hud._close_workspace()
	var record: Dictionary=DROPS.variant_item(DROPS.definition_id(str(KNIGHT_PACK)).get("native_record",{}),1)
	if not check(not STACK.draw_ticket_profile(record).is_empty(),"the installed typed knight skill draw pack has an owned-item route"):return
	if w._find_catalog_item_record(str(record.name)).get("source_item_class_id",0)!=KNIGHT_PACK:
		w.catalog_db["아이템"].append(record)
		w._index_catalog_item_sources()
	if not check(INVENTORY.commit(w,[{"item_class_id":KNIGHT_PACK,"amount":2,"bless_raw":1,"enchant":0}],{"kind":"qa_skill_draw_workflow"}),"two controlled original pack receipts enter the bag"):return
	var uid: String=""
	for key: String in w.item_instances:
		if STACK.proof(w,key).get("receipt",{}).get("item_class_id")==KNIGHT_PACK:
			uid=key
			break
	var name: String=str(record.name)
	var quote: Dictionary=w.source_shop.quote_inventory_ticket(name,{},uid)
	if not check(quote.get("ok",false) and quote.get("draw_count",0)==10,"the original knight pack quotes ten results: "+str(quote.get("reason",""))):return
	var before: Dictionary=w.skill_cards523.export_state().get("owned",{}).duplicate(true)
	var reference: String=name+"@@@"+uid
	w.hud.inventory_item_activated.emit(reference)
	await settle()
	# The HUD busy guard is an invisible Control on UI52. Only the
	# mounted result screen knows which cards are visible and turned.
	var ui=w.hud.original_main_ui_controller
	if not check(is_instance_valid(ui),"installed original HUD"):return
	var first=ui.feature_window("card_gacha_result")
	if not check(first!=null and first.is_open() and first.category=="스킬 카드" and first.results.size()==10,"original ten-card reward"):return
	var results: Array=first.results.duplicate()
	var disk: String=FileAccess.get_sha256(w.save_path())
	var learned: Dictionary=w.original_skills.catalog.export_state().duplicate(true)
	w.hud.inventory_item_activated.emit(reference)
	check(STACK.proof(w,uid).get("remaining")==1 and FileAccess.get_sha256(w.save_path())==disk,"draw blocked during reveal")
	for i in 36:await process_frame
	await touch52(first._scene,"open_card")
	check(first.opened.count(true)==1,"one open")
	for wait in 180:
		if _original_face_visible(first._scene):break
		await process_frame
	check(_original_face_visible(first._scene),"an installed original asset is visible on the first revealed skill card")
	await touch52(first._scene,"open_all")
	check(first.page_open(),"open all")
	await touch52(first._scene,"_close_requested")
	check(not first.is_open(),"original reveal closes")
	for entry: Dictionary in results:
		var id: int=entry.source_buff_card_id
		check(int(entry.card_id)==id and int(w.skill_cards523.card(id).get("SpellClassID",-1))==int(entry.spell_class_id) and CASH.skill_draw_allows_class(w.skill_cards523.card(id),CASH.current_class(w)),"each visible result is an exact eligible card")
		before[str(id)]=int(before.get(str(id),0))+1
	check(not w.hud.is_card_reveal_busy() and w.skill_cards523.export_state().owned==before and w.original_skills.catalog.export_state()==learned
		and FileAccess.get_sha256(w.save_path())==disk,"the reveal does not change the ten committed cards or learn twice")

func awakening_portraits(w: Node) -> void:
	for category: String in CARDS.CATEGORIES:
		var shown: Dictionary={}
		for row: Dictionary in w.catalog_db[category]:
			if PORTRAITS.detail(row,true,false).get("texture") is Texture2D:
				shown=row
				break
		if not check(not shown.is_empty(),"selected pack has an exact "+category+" portrait"):continue
		for success: bool in [true,false]:
			w.hud.present_option_awakening_result(shown,{"ok":true,"success":success,"category":category},{"reduced_motion":true})
			await settle()
			if not check(w.hud.source_awakening_result_is_open(),"installed result scene mounts for "+category):continue
			await _read_result(w,success)
		var fallback: Control=FALLBACK_REVEAL.new()
		root.add_child(fallback)
		fallback.present(shown,{"success":false,"category":category},{"reduced_motion":true})
		fallback.skip_to_result()
		check(fallback.portrait.is_visible_in_tree() and fallback.portrait.texture==PORTRAITS.detail(shown,true,false).texture
			and fallback.portrait.get_rect().get_center()==fallback.center,"the alternate result also visibly mounts the exact portrait at the center")
		fallback.queue_free()
		await settle()

func _original_face_visible(scene: Node) -> bool:
	var face: Node=scene.find_child("SkillCardResultFace",true,false)
	if face==null:return false
	for node in face.find_children("*","Node2D",true,false):
		if not node.has_meta("source523_original_asset") or not node.has_meta("source_sprite"):continue
		var picture: Sprite2D=node.get_meta("source_sprite")
		if picture.is_visible_in_tree() and picture.texture!=null:return true
	return false

func touch52(host: Node,method: String) -> void:
	for n in host.find_children("*","Node2D",true,false):
		if not n.has_meta("source_button"):continue
		var b=n.get_meta("source_button")
		if b._activation.get_method()!=method or not b._input_available():continue
		var area=b._input_area
		if not b._hit_viewport(area.get_global_transform_with_canvas()*(area.size/2.0)):continue
		await _tap(area)
		return
	check(false,"no visible button "+method)
