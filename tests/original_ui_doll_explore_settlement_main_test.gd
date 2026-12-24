extends SceneTree
## Original UI + expedition pack + definitions; all state lives in a disposable
## Main profile. Fixtures force a death, completion and one stored book to run
## the existing controls without waiting eight hours or choosing a random drop.

const QA := preload("res://tests/qa_class_selection.gd")
const RAW := preload("res://scripts/resources/current523_definition_rows.gd")
const AWAKEN := preload("res://scripts/cards/skill_awakening_service.gd")
const CHANGE := preload("res://scripts/ui/original_ui/source_main_change_window.gd")
const EXPLORE := preload("res://scripts/ui/original_ui/source_main_doll_explore_window.gd")
var w: Node
var checks: int = 0
var failures: Array[String] = []

func _initialize() -> void:
	run.call_deferred()

func ck(ok: bool, msg: String) -> bool:
	checks += 1
	if not ok:
		failures.append(msg)
		printerr("DOLL_CONDITIONS_MAIN_FAIL ", msg)
	return ok

func refuse(_path: String, _payload: Dictionary) -> Error:
	return ERR_CANT_CREATE

func tap(control: Control) -> void:
	for pressed: bool in [true, false]:
		var event := InputEventScreenTouch.new()
		event.index = 14
		event.pressed = pressed
		event.position = control.get_global_transform_with_canvas() * (control.size * 0.5)
		root.push_input(event, true)

func review() -> Variant:
	return w.hud.get_node_or_null("Root/TwilightConfirmation")

func accept_review() -> void:
	var dialog: Variant = review()
	var count: int = 0
	while is_instance_valid(dialog) and not dialog.is_queued_for_deletion() and count < 8:
		tap(dialog.confirm_button)
		count += 1
		await process_frame
	ck(count > 0 and review() == null, "confirmation completes through actual touch")

func run() -> void:
	var path: String=OS.get_environment("TWILIGHT_EXPEDITION_TEST_DEFINITIONS")
	if ck(not path.is_empty() and not FileAccess.file_exists("user://twilight_v20_save.json"),"isolated current source definitions"):
		root.size=Vector2i(1280,720)
		w=load("res://Main.tscn").instantiate()
		root.add_child(w)
		w.set_process(false)
		w.save_timer=-100000
		if ck(QA.enter_game(w,"기사"),"actual Main"):
			w.field_population.set_process(false)
			w.player.set_physics_process(false)
			await explore(path)
		w.queue_free()
		await process_frame
	print("DOLL_CONDITIONS_MAIN_RESULT ",JSON.stringify({"checks":checks,"failures":failures}))
	quit(0 if failures.is_empty() else 1)

func action(window: RefCounted, method: StringName, args: Array=[]) -> bool:
	for node: Node in window._scene.find_children("*","Node2D",true,false):
		if not node.has_meta("source_button"):continue
		var button: Variant=node.get_meta("source_button")
		var callback: Callable=button._activation
		if callback.get_method()!=method or callback.get_bound_arguments()!=args or not button._input_available():continue
		tap(button._input_area)
		await process_frame
		return ck(true,"actual control %s" % method)
	return ck(false,"actual control %s missing" % method)

func review_text() -> String:
	var dialog: Variant=review()
	var text: PackedStringArray=[]
	if is_instance_valid(dialog):
		if dialog.get_script()==preload("res://scripts/ui/original_ui/source_main_awakening_review.gd"):
			text.append(dialog._title_label.original_options.text)
			text.append(dialog._body_label.original_options.text)
		else:
			for label: Label in dialog.find_children("*","Label",true,false):text.append(label.text)
	return "\n".join(text)

func marker_positions(window: RefCounted) -> Dictionary:
	var positions: Dictionary = {}
	for node: Node in window._scene.find_children("*", "Node2D", true, false):
		if not node.has_meta("source_button"): continue
		var button: Variant = node.get_meta("source_button")
		var callback: Callable = button._activation
		if callback.get_method() != &"_spot_pressed" or not button._input_available(): continue
		var marker: Node2D = node
		while marker != null and marker.get("source_member") != EXPLORE.EXPLORE_SPOT:
			marker = marker.get_parent() as Node2D
		if marker != null: positions[int(callback.get_bound_arguments()[0])] = marker.position
	return positions

func log_text(window: RefCounted, name: String) -> String:
	var labels: PackedStringArray = []
	for node: Node in window._scene.find_children(name, "Node2D", true, false):
		if node.get_meta("original_ui_source", {}).get("scene") == EXPLORE.EXPLORE_LOG_ROW:
			labels.append("\n".join(node.get_meta("source_text").source_lines))
	return "|".join(labels)

func explore(path: String) -> void:
	OS.set_environment("TWILIGHT_PATCH523_CONTENT",path)
	RAW.reset()
	w.catalog_db=w.BASE508.apply_catalog(w.catalog_db)
	w.card_draw_fusion.configure(w.catalog_db)
	AWAKEN.install_book_definitions(w.catalog_db)
	w._index_catalog_item_sources()
	w.skill_awakening=w.SKILL_AWAKENING.new()
	w.skill_awakening.configure(w)
	var catalog: RefCounted=w.get_expedition_catalog()
	if not ck(catalog.ready() and catalog.spots(2).size()==12,"twelve exact doll regions"):return
	var normal: Dictionary={}
	var brighter: Dictionary={}
	var spell_id: int=0
	for row: Dictionary in w.catalog_db.get("마법인형",[]):
		var source: Dictionary=catalog.record("BuffCard",int(row.get("source_card_id",0)))
		if source.is_empty() or int(source.ServerLimitSetID)!=0 or int(source.StartDateTimeID)!=0 or int(source.EndDateTimeID)!=0:continue
		var id: String=w.CARD_DRAW_FUSION.card_id(row)
		if normal.is_empty() and int(source.GradeID)==3:
			var candidates: Array=w.skill_awakening.core.candidates(id)
			if not candidates.is_empty():
				normal=row
				spell_id=int(candidates[0].spell_id)
		elif brighter.is_empty() and int(source.GradeID)>3:brighter=row
	if not ck(not normal.is_empty() and not brighter.is_empty(),"two genuine dolls, only the lower one awakened"):return
	var low: String=w.CARD_DRAW_FUSION.card_id(normal)
	var high: String=w.CARD_DRAW_FUSION.card_id(brighter)
	w.card_draw_fusion.owned["마법인형"]={low:true,high:true}
	w.skill_awakening.progress.cards[low]={"spell_id":spell_id,"level":5,"experience":"0"}
	w.equipped_catalog["마법인형"]={}
	w.gold=200000
	var runtime: RefCounted=w.expedition_local
	if not ck(runtime.prepare(1,[low]).get("ok",false) and not runtime.prepare(1,[high]).get("ok",true),"existing 523 spot/group makes only the rare doll eligible"):return
	var h: Node=w.hud
	h.toggle_menu()
	await process_frame
	# 인형 탐험 opens from 마법인형 > 탐험 (renewal_hud.ORIGINAL_ROUTE_TILES; the
	# kept tiles of the original menu are checked by menu_original_routes_main_test).
	var tile: Button=h.menu_page.find_child("MenuTile_마법인형",true,false)
	if not ck(is_instance_valid(tile) and tile.is_visible_in_tree(),"real 마법인형 menu tile"):return
	h.menu_scroll_view.ensure_control_visible(tile)
	await process_frame
	tap(tile)
	for i: int in 3:await process_frame
	var controller: Node=h.original_main_ui_controller
	var explore: Variant=controller._change_window._scene.source_nodes.get(preload("res://scripts/ui/original_ui/source_main_change_window.gd").EXPLORE_OFF) if is_instance_valid(controller) and controller.change_window_is_open() else null
	if not ck(explore!=null and explore.is_visible_in_tree(),"the 마법인형 window shows its 탐험 tab"):return
	tap(explore.get_meta("source_button")._input_area)
	await process_frame
	if not ck(is_instance_valid(controller) and controller.feature_window_is_open("doll_explore"),"original doll owner opens %s %s" % [h.active_section,str(h.original_main_ui_status.get("doll_explore_window",{}))]):return
	var window: RefCounted=controller.feature_window("doll_explore")
	var exact_log: bool = not OS.get_environment("TWILIGHT_SOURCE523_UI_ICONS").is_empty()
	var markers: Dictionary = marker_positions(window)
	ck(markers.size() == 12 and (markers.get(1, Vector2.ZERO) as Vector2).distance_to(Vector2(63, -92)) < 0.01 and
		(markers.get(82, Vector2.ZERO) as Vector2).distance_to(Vector2(607, -316)) < 0.01 and
		(markers.get(223, Vector2.ZERO) as Vector2).distance_to(Vector2(549, -114)) < 0.01,
		"all twelve markers mount; island, tower and dark-elf sanctuary use the authored map and SpotAsset coordinates")
	if not await action(window,&"_help"):return
	ck(h.message_label.text.contains("동시 5곳") and h.message_label.text.contains("일일 15회"),"help matches the two original limits")
	if window._help_box!=null:window._help_box.close()
	if not await action(window,&"_spot_pressed",[223]):return
	if not await action(window,&"_auto_party"):return
	ck(window.party.is_empty(),"restricted spot 223 does not auto-select a doll")
	if not await action(window,&"_close_popup"):return
	if not await action(window,&"_spot_pressed",[1]):return
	if not await action(window,&"_auto_party"):return
	ck(window.party==[low] and window.last_result.filled.popup_fill.ready,"selected spot chooses the actually eligible doll")
	# Keep testing the original payment paths on the baseline too.
	if window.party!=[low]:window.party.assign([low]); window.refresh()
	if not await action(window,&"_start"):return
	if not ck(review_text().contains("10,000"),"actual original spot charge preview"):return
	await accept_review()
	if not ck(runtime.state.jobs.size()==1 and w.gold==190000 and runtime.state.jobs[0].remaining==28800,"real spot #1 starts, saves and charges exactly 10,000"):return
	var job: Dictionary=runtime.state.jobs[0]
	var job_id: int=int(job.id)
	job.status="dead"
	job.sim.hp=0
	if not ck(w._save_game(true)==OK,"disposable death state checkpoint"):return
	var before: String=FileAccess.get_sha256(w.save_path())
	var diamonds: int=runtime.diamond_balance()
	if not await action(window,&"_spot_pressed",[1]):return
	ck(window.last_result.filled.popup_fill.get("log_rows",0) == (1 if exact_log else 0),
		"old job with last_event opens whether or not the original log prefab is installed")
	if not await action(window,&"_job_action",["revive"]):return
	ck(review_text().contains("마법인형 탐험") and review_text().contains("아데나 10,000") and not review_text().contains("50다이아"),"confirmation names the actual doll operation and fee")
	w.equipment_collections.test_save_writer=refuse
	await accept_review()
	w.equipment_collections.test_save_writer=Callable()
	ck(runtime.state.jobs[0].status=="dead" and w.gold==190000 and FileAccess.get_sha256(w.save_path())==before and runtime.diamond_balance()==diamonds,"refused revive preserves old job, balances and save bytes")
	if not await action(window,&"_job_action",["revive"]):return
	await accept_review()
	if not ck(runtime.state.jobs[0].status=="running" and w.gold==180000 and runtime.state.jobs[0].sim.resurrections==1 and runtime.diamond_balance()==diamonds,"confirmation charges only the displayed currency, once"):return
	for code: String in runtime.state.jobs[0].sim.policy.normal_event_weights:
		runtime.state.jobs[0].sim.policy.normal_event_weights[code]=1 if code=="101" else 0
	var sim: Dictionary=runtime.state.jobs[0].sim
	var start_hp: int=int(sim.hp)
	var interval: int=int(sim.policy.event_interval_seconds)
	var after_revive: String=FileAccess.get_sha256(w.save_path())
	w.equipment_collections.test_save_writer=refuse
	runtime.advance(interval)
	w.equipment_collections.test_save_writer=Callable()
	ck(not runtime.state.jobs[0].sim.has("doll_log") and runtime.state.jobs[0].sim.hp==start_hp and
		FileAccess.get_sha256(w.save_path())==after_revive, "refused event saves neither damage nor the activity row")
	runtime.advance(interval)
	sim=runtime.state.jobs[0].sim
	ck(sim.get("doll_log",[]).size()==1 and sim.doll_log[0].event_id==72 and
		sim.doll_log[0].hp_change==-20 and sim.hp==start_hp-20, "retry commits the original linked event and actual HP change once")
	w._load_game(true)
	ck(runtime.state.jobs[0].sim.get("doll_log",[]).size()==1, "recent event survives reloading a real Main save")
	h._navigate("마법인형")
	await process_frame
	if not ck(controller.change_window_is_open(), "doll catalog entry for the same status popup"):return
	var explore_tab: Node2D=controller._change_window._scene.source_nodes.get(CHANGE.EXPLORE_OFF)
	if not ck(is_instance_valid(explore_tab) and explore_tab.is_visible_in_tree(), "real explore tab ready for touch"):return
	tap(explore_tab.get_meta("source_button")._input_area)
	await process_frame
	if not ck(controller.feature_window_is_open("doll_explore") and controller.feature_window("doll_explore")==window, "actual doll tab touch opens the same controller"):return
	if not await action(window,&"_spot_pressed",[1]):return
	if exact_log:
		ck(log_text(window,"Text_Info")=="넘어짐 · HP -20" and log_text(window,"Text_Time")=="00:09:00",
			"authored activity row contains the source event, recorded HP loss and its expedition time")
	else:
		ck(window.last_result.filled.popup_fill.get("log_rows",0)==0 and window.popup=="info",
			"older UI pack keeps the functional original status popup")
	for code: String in runtime.state.jobs[0].sim.policy.normal_event_weights:
		runtime.state.jobs[0].sim.policy.normal_event_weights[code]=1 if code=="71" else 0
	runtime.advance(28800)
	var reward: Dictionary=runtime.settlement_view(job_id)
	if not ck(reward.get("claimable",false) and int(reward.get("reward",{}).get("ID",0))==136194 and int(reward.get("item",{}).get("ID",0))==166594,"original completion contract binds exact reward and box"):return
	window.refresh()
	ck(runtime.state.jobs[0].sim.get("doll_log",[]).size()==7 and
		window.last_result.filled.popup_fill.get("log_rows",0)==(7 if exact_log else 0),
		"long expedition retains only seven recent entries through completion")
	if exact_log:ck(log_text(window,"Text_Info").split("|")[0]=="아무일없음","visible row uses the original wording of event 663")
	if not await action(window,&"_job_action",["claim"]):return
	await accept_review()
	ck(runtime.state.jobs.is_empty() and int(runtime.state.storage.get("166594:1:0",0))==1 and not runtime.claim(job_id).get("ok",true),"actual completion button puts one exact original box in storage, without replay")
	if window._use(window.RESULT_POPUPS[2]):
		ck(window.popup=="result" and not window._settled.stopped,"a finished run opens the original 보상 window")
		ck(int(window.last_result.filled.popup_fill.completion)==1 and int(window._settled.completion[0].class_id)==166594,"the 보상 window shows that box")
		if not await action(window,&"_close_popup"):return
	w._load_game(true)
	ck(w.gold==180000 and int(w.expedition_local.state.storage.get("166594:1:0",0))==1,"restoring the save keeps payment and original completion reward")

	# Use the exact book the source-awakening owner requires for this doll.
	# Seed only the storage entry, then drive the real withdrawal and book use.
	var requirement: Dictionary = w.skill_awakening.core.book_requirement(low)
	var id: int = int(requirement.get("item_class_id", 0))
	var key: String = "%d:1:0" % id
	if not ck(not catalog.record("ItemClass", id).is_empty(), "expedition has the exact original awakening book row"): return
	runtime.state.storage[key] = 1
	if not ck(w._save_game(true) == OK, "checkpoint one source book in expedition storage"): return
	if not await action(window, &"_storage"): return
	if window.popup=="storage":
		# With the complete selection this opens the native batch owner.
		# Keep exercising the individual book owner and its failure path.
		if not ck(int(window.last_result.filled.popup_fill.items)==runtime.state.storage.size(),"native storage mirrors the actual source book and box"):return
		if not await action(window,&"_close_popup"):return
		h.open_expedition()
		await process_frame
	var storage: Control = h.workspace.find_child("ExpeditionSourceView", true, false)
	if not ck(is_instance_valid(storage) and storage.is_visible_in_tree(), "authored storage button opens the existing storage owner"): return
	var index: int = -1
	for i: int in range(storage.storage_picker.item_count):
		if storage.storage_picker.get_item_metadata(i) == key: index = i
	if not ck(index >= 0, "the current awakening book is listed by exact key"): return
	storage.storage_picker.select(index)
	storage.storage_picker.item_selected.emit(index)
	await process_frame
	var checkpoint: String = FileAccess.get_sha256(w.save_path())
	w.equipment_collections.test_save_writer = refuse
	tap(storage.withdraw_button)
	await process_frame
	await accept_review()
	w.equipment_collections.test_save_writer = Callable()
	ck(runtime.state.storage.get(key) == 1 and FileAccess.get_sha256(w.save_path()) == checkpoint, "refused withdrawal preserves storage and disk")
	tap(storage.withdraw_button)
	await process_frame
	await accept_review()
	var name: String = str(runtime.state.issued.get(key, ""))
	var physical_id: String = ""
	for uid: String in w.item_instances:
		if w.item_instances[uid].name == name: physical_id = uid
	if not ck(not physical_id.is_empty() and w.inventory.get(name) == 1 and not runtime.state.storage.has(key),
			"withdrawal creates exactly one owned physical book with its issued name"): return
	var record: Dictionary = w.item_instances[physical_id].record
	ck(record.source_item == catalog.record("ItemClass", id) and record.source_definition_archive == RAW.identity() and
		record.sourceId == requirement.saved_item_source_id, "saved key and current raw definition both match the real book owner")
	w._load_game(true)
	ck(w.item_instances.has(physical_id) and w.inventory.get(name) == 1, "book ownership survives reload")
	h.open_card_skill_awakening("마법인형", low)
	await process_frame
	if not ck(controller.feature_window_is_open("card_awakening"), "real source awakening UI opens from current doll"): return
	var awakening: RefCounted = controller.feature_window("card_awakening")
	var cost_before: int = w.gold
	var revision: int = w.skill_awakening.progress.revision
	# Rare doll policy is 100,000 adena; the player already has enough.
	if not await action(awakening, &"_review"): return
	await accept_review()
	ck(not w.inventory.has(name) and not w.item_instances.has(physical_id) and w.gold == cost_before - int(requirement.fee) and
		w.skill_awakening.progress.revision == revision + 1, "the source awakening UI consumes that same book and only the existing fee")
	w._load_game(true)
	ck(not w.inventory.has(name) and not runtime.state.storage.has(key), "a paid book does not reappear after loading")
