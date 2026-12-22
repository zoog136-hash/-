extends SceneTree
## 스킬 카드 합성 / 강화: the client's own sentences on actual Main, by touch.
## Needs the original 523 tables and UI pack (--source523-pack). Every shown
## line is compared with the installed table row, so a wrong ID or a fallback
## fails here. Outcomes come from the feature's own rng and probabilities.
## -- --capture-dir=<dir> saves screenshots (never commit them).
const DEF=preload("res://scripts/resources/current523_definition_rows.gd")
const PRESENCE=preload("res://tests/pack_presence.gd")
const QA=preload("res://tests/qa_class_selection.gd")
const WINDOW=preload("res://scripts/ui/original_ui/source_main_skill_card_window.gd")
const POPUP=preload("res://scripts/ui/original_ui/source_main_compose_probability_window.gd")
const CARD: int=14991
var checks: int=0
var failures: Array[String]=[]
var evidence: Dictionary={}
var capture_dir: String=""
var ran: bool=false
var w: Node
var hud: Node
var window: RefCounted
var user_files: Dictionary={}

func _initialize() -> void:
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--capture-dir="):capture_dir=arg.trim_prefix("--capture-dir=")
	run.call_deferred()

func ck(ok: bool, note: String) -> bool:
	checks+=1
	if not ok:
		failures.append(note)
		printerr("SKILL_CARD_ORIGINAL_TEXTS_FAIL: ",note)
	return ok

func table_text(entry: Array, value: String="") -> String:
	return str(DEF.row(str(entry[0]),int(entry[1])).get("Description","")).strip_edges().replace("{0}",value)

func run() -> void:
	for entry: Array in [WINDOW.TEXT_MERGE_CHANCE,WINDOW.TEXT_LEVELUP_CHANCE,WINDOW.TEXT_LEVELUP_SUCCESS,WINDOW.TEXT_LEVELUP_FAILURE,WINDOW.TEXT_MAX_LEVEL,WINDOW.TEXT_LOCKED,WINDOW.TEXT_MERGE_SHORT]:
		ck(not str(entry[2]).is_empty(),"a sentence without the tables")
		if not DEF.not_installed():ck(table_text(entry)==str(entry[2]).replace("{0}",""),"%s #%d is the pinned sentence" % [entry[0],entry[1]])
	ck(WINDOW.chance_value(66.7)=="66.7" and WINDOW.chance_value(1.0)=="1","the {0} value has no second % sign")
	if not DEF.not_installed():
		# A fresh character; everything under user:// is put back at the end.
		snapshot_user("user://")
		for full: String in user_files:
			if full.get_file().begins_with("twilight_v20_save"):DirAccess.remove_absolute(full)
		await main_flow()
		if is_instance_valid(w):
			w.queue_free()
			await process_frame
		restore_user("user://")
	print("SKILL_CARD_ORIGINAL_TEXTS_RESULT ",JSON.stringify(PRESENCE.partial({"checks":checks,"failures":failures,"evidence":evidence},ran,"skill card window on actual Main")))
	quit(0 if failures.is_empty() else 1)

func snapshot_user(path: String) -> void:
	var dir := DirAccess.open(path)
	if dir == null: return
	for file: String in dir.get_files(): user_files[path.path_join(file)] = FileAccess.get_file_as_bytes(path.path_join(file))
	for sub: String in dir.get_directories(): snapshot_user(path.path_join(sub))

func restore_user(path: String) -> void:
	var dir := DirAccess.open(path)
	if dir == null: return
	for sub: String in dir.get_directories(): restore_user(path.path_join(sub))
	for file: String in dir.get_files():
		var full: String = path.path_join(file)
		if not user_files.has(full): DirAccess.remove_absolute(full)
	for full: String in user_files:
		if full.get_base_dir() != path: continue
		var current: PackedByteArray = FileAccess.get_file_as_bytes(full) if FileAccess.file_exists(full) else PackedByteArray()
		if current != user_files[full]:
			var out := FileAccess.open(full, FileAccess.WRITE)
			if out != null: out.store_buffer(user_files[full]); out.close()

func press(suffix: String) -> bool:
	var located: Dictionary=window._locate(window._scene,window._out,suffix)
	if not ck(located.get("ok",false),"authored control "+suffix):return false
	var area: Control=located.player.source_nodes[located.offset].get_meta("source_button")._input_area
	if not ck(is_instance_valid(area) and area.is_visible_in_tree(),"visible control "+suffix):return false
	for pressed: bool in [true,false]:
		var event:=InputEventScreenTouch.new()
		event.index=3;event.pressed=pressed
		event.position=area.get_global_transform_with_canvas()*(area.size*0.5)
		root.push_input(event,true)
		await process_frame
	await process_frame
	return true

func shown() -> String:
	return str(hud.message_label.text)

func answer(accept: bool) -> void:
	for i: int in 8:
		var dialog: Variant=hud.get_node_or_null("Root/TwilightConfirmation")
		if not is_instance_valid(dialog) or dialog.is_queued_for_deletion():return
		var button: Control=dialog.confirm_button if accept else dialog.cancel_button
		for pressed: bool in [true,false]:
			var event:=InputEventScreenTouch.new()
			event.index=4;event.pressed=pressed
			event.position=button.get_global_transform_with_canvas()*(button.size*0.5)
			root.push_input(event,true)
		await process_frame

func capture(label: String) -> void:
	if capture_dir.is_empty():return
	await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute(capture_dir)
	root.get_texture().get_image().save_png(capture_dir.path_join(label+".png"))

## A state of the feature's rng whose next roll wins / loses at `probability`.
func seed_for(success: bool, probability: int) -> int:
	var rng:=RandomNumberGenerator.new()
	for value: int in range(1,100000):
		rng.seed=value
		var before: int=rng.state
		if (rng.randi_range(0,999999)<probability)==success:return before
	return 0

func main_flow() -> void:
	root.size=Vector2i(2000,897)
	w=load("res://Main.tscn").instantiate()
	root.add_child(w)
	w.save_timer=-100000
	if not ck(QA.enter_game(w,"마법사"),"actual mage Main"):return
	await process_frame
	w.field_population.set_process(false)
	w.player.set_physics_process(false)
	hud=w.hud
	var feature: RefCounted=w.skill_cards523
	var cards: Array=[]
	cards.resize(30)
	cards.fill(CARD)
	if not ck(feature.acquire(cards).get("ok",false) and feature.spare(CARD)==29,"29 duplicates"):return
	w.gold=100000000
	var t0: int=Time.get_ticks_usec()
	hud.open_skill_cards()
	evidence["open_ms"]=snappedf((Time.get_ticks_usec()-t0)/1000.0,0.1)
	await process_frame
	# Tables without the UI pack: no original window to look at.
	if not is_instance_valid(hud.original_main_ui_controller):return
	window=hud.original_main_ui_controller.feature_window("skill_cards")
	if not ck(window!=null and window.is_open(),"the original skill card window opens"):return
	ran=true
	evidence["nodes"]=window._scene.find_children("*","",true,false).size()
	var info: String=WINDOW.COMPOSE_INFO
	if not await press("Nd_SkillCard_Tab/Btn_Compose_Off"):return
	await press(info+"Btn_Probability")
	await capture("compose_probability")
	# With the original popup in the installed complete UI the sentence stands
	# in it; without it, in the message line. The game pack always has the
	# manifest that holds its records, with or without the .csb files.
	var installed: bool=not OS.get_environment("TWILIGHT_SOURCE523_UI_ICONS").is_empty()
	evidence["probability_popup"]=installed
	ck((window.probability_scene()!=null)==installed,"합성 확률 opens the original popup exactly when it is installed")
	if window.probability_scene()!=null:
		var popup: RefCounted=window._probability
		for entry: Array in [[POPUP.CHANCE,table_text(WINDOW.TEXT_MERGE_CHANCE,"1")],["Nd_Info/Label_Title",table_text(["UITextData_Korean",53924])],["Nd_Info/Panel_Probability/Label_Title",table_text(["UITextData_Korean",57213])]]:
			var located: Dictionary=popup._locate(popup._scene,popup._out,entry[0])
			var text: String=str(located.player.source_nodes[located.offset].get_meta("source_text").original_options.text) if located.get("ok",false) else ""
			ck(text==entry[1] and not text.is_empty(),"합성 확률 창: "+text)
		popup._close_requested()
		ck(window.probability_scene()==null and window.is_open(),"닫 기 leaves the skill card window")
	else:
		ck(shown()==table_text(WINDOW.TEXT_MERGE_CHANCE,"1"),"합성 확률: "+shown())
	await press(info+"Btn_Auto")
	ck(window._registered_count()==8,"the original eight cards register")
	window._unregister(window.registered.keys()[0])
	window._merge()
	ck(shown()==table_text(WINDOW.TEXT_MERGE_SHORT) and hud.get_node_or_null("Root/TwilightConfirmation")==null and feature.spare(CARD)==29,"재료 부족: "+shown())
	await press(info+"Btn_Auto")
	await press(info+"Btn_Compose")
	await answer(false)
	ck(feature.spare(CARD)==29,"취소 keeps the cards")
	feature.change_material_lock(CARD,true)
	window._stage()
	window._slot_tap(0)
	ck(shown()==table_text(WINDOW.TEXT_LOCKED),"잠금: "+shown())
	feature.change_material_lock(CARD,false)
	window._tab("skill")
	window._grade(1)
	var index: int=window._deck_of(1).find_custom(func(c: Dictionary) -> bool:return int(c.card_id)==CARD)
	if not ck(index>=0,"the card is in the deck"):return
	window._slot_tap(index)
	await press(WINDOW.DETAIL+"Nd_Btn_Set/Nd_Enchant/Btn_Skill")
	if not ck(window.tab=="enchant","스킬 강화 opens"):return
	var icon: Dictionary=window._locate(window._scene,window._out,WINDOW.ENCHANT_ICON)
	ck(window.last_result.filled.get("icon",false) and icon.get("ok",false) and icon.player.source_nodes[icon.offset].is_visible_in_tree(),"the enhanced card shows its spell picture")
	var quote: Dictionary=window._levelup_quote()
	await press("Nd_Skill/Nd_Skill/Btn_Probability")
	ck(shown()==table_text(WINDOW.TEXT_LEVELUP_CHANCE,WINDOW.chance_value(float(quote.probability_percent))),"강화 확률: "+shown())
	await capture("enchant_probability")
	for success: bool in [false,true]:
		await press("Nd_Inventory/Btn_Auto")
		quote=window._levelup_quote()
		if not ck(quote.get("attempt",false),"a full gauge offers the attempt: "+str(quote.get("reason",""))):return
		var level: int=int(quote.level)
		feature.rng.state=seed_for(success,int(quote.probability))
		await press("Nd_Skill/Nd_Skill/Btn_Production")
		await answer(true)
		ck(shown()==table_text(WINDOW.TEXT_LEVELUP_SUCCESS if success else WINDOW.TEXT_LEVELUP_FAILURE),"강화 결과: "+shown())
		ck(int(window._card().level)==level+(1 if success else 0),"the feature's own outcome")
		await capture("enchant_success" if success else "enchant_failure")
	var spare: int=feature.spare(CARD)
	w._load_game(true)
	ck(feature.spare(CARD)==spare and int(feature.export_state().cards[str(CARD)].level)==1,"재로드 keeps the level and the cards")
	hud._close_workspace()
