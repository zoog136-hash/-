extends SceneTree
## Actual Main, original compose/confirm/result controls, and the real save.
## (It used to extend native_skill_coupon_main_test.gd; that TJ coupon test was
## removed with the coupon system on 2026-12-08, so its shared helpers live here.)
const RAW = preload("res://scripts/resources/current523_definition_rows.gd")
const INV = preload("res://scripts/loot/patch523_item_inventory.gd")
const STACK = preload("res://scripts/loot/current523_native_stack.gd")
const QA = preload("res://tests/qa_class_selection.gd")
const SKILL_WINDOW=preload("res://scripts/ui/original_ui/source_main_skill_card_window.gd")
const ICE_SPIKE_CARD := 14991
var w: Node
var checks := 0
var failures: Array[String] = []
var rejected := {}

func ck(ok: bool, msg: String) -> bool:
	checks+=1
	if not ok:
		failures.append(msg)
		printerr("SKILL_CARD_FUSION_MAIN_FAIL ",msg)
	return ok

func refuse(_path: String, payload: Dictionary) -> Error:
	rejected=payload
	return ERR_CANT_CREATE

func _initialize() -> void: run.call_deferred()

func seed_for(success: bool, probability: int) -> int:
	var rng := RandomNumberGenerator.new()
	for value: int in range(1,100000):
		rng.seed=value
		var before := rng.state
		if (rng.randi_range(0,999999)<probability)==success: return before
	return 0

func uid_of(id: int) -> String:
	for uid: String in w.item_instances:
		if int(STACK.proof(w,uid).get("receipt",{}).get("item_class_id",0))==id: return uid
	return ""

## A control the window no longer shows: absent, or not visible in the tree.
func hidden(window: RefCounted, suffix: String) -> bool:
	var located: Dictionary=window._locate(window._scene,window._out,suffix)
	if not located.get("ok",false):return true
	var node: Variant=located.player.source_nodes.get(located.offset)
	return not (is_instance_valid(node) and node is CanvasItem and (node as CanvasItem).is_visible_in_tree())

func run() -> void:
	var archive: String=OS.get_environment("TWILIGHT_SKILL_COUPON_DEFINITIONS")
	if not archive.is_empty() and ck(not FileAccess.file_exists("user://twilight_v20_save.json"),"isolated save"):
		OS.set_environment("TWILIGHT_PATCH523_CONTENT",archive)
		RAW.reset()
		root.size=Vector2i(2048,919)
		w=load("res://Main.tscn").instantiate()
		root.add_child(w);w.set_process(false);w.save_timer=-100000
		if ck(QA.enter_game(w,"마법사"),"actual mage Main"):
			await process_frame
			w.field_population.set_process(false);w.player.set_physics_process(false)
			await fusion()
			w.hud._close_workspace()
			await process_frame
		w.queue_free()
		await process_frame
	print("SKILL_CARD_FUSION_MAIN_RESULT ",JSON.stringify({"checks":checks,"failures":failures}))
	quit(0 if failures.is_empty() else 1)

func tap(control: Control) -> void:
	for pressed: bool in [true,false]:
		var event:=InputEventScreenTouch.new()
		event.index=14;event.pressed=pressed
		event.position=control.get_global_transform_with_canvas()*(control.size*0.5)
		root.push_input(event,true)

func press(window: RefCounted, suffix: String) -> bool:
	var located: Dictionary=window._locate(window._scene,window._out,suffix)
	if not ck(located.get("ok",false),"authored control: "+suffix):return false
	var widget: Node2D=located.player.source_nodes[located.offset]
	var button: Control=widget.get_meta("source_button")._input_area
	if not ck(is_instance_valid(button) and button.is_visible_in_tree(),"visible input: "+suffix):return false
	tap(button)
	return true

func review() -> Variant:
	return w.hud.get_node_or_null("Root/TwilightConfirmation")

func opaque_caption(window: RefCounted, expected: String) -> bool:
	var located: Dictionary=window._locate(window._scene,window._out,SKILL_WINDOW.COMPOSE_INFO+"Nd_Card")
	if not located.get("ok",false):return false
	var host: Node2D=located.player.source_nodes[located.offset]
	for scene: Node in host.get_children():
		if scene.get("source_member")!=SKILL_WINDOW.FUSION_CARD:continue
		for frame: int in range(30):
			if not scene.playback_status().playing:break
			await process_frame
		for node: Node2D in scene.source_nodes.values():
			if not node.has_meta("source_text"):continue
			var label: Variant=node.get_meta("source_text")
			if is_instance_valid(label) and label.is_visible_in_tree() and label.original_options.text==expected:
				return label.modulate.a>=0.99
	return false

func accept_review() -> void:
	var dialog: Variant=review()
	var count: int=0
	while is_instance_valid(dialog) and not dialog.is_queued_for_deletion() and count<8:
		tap(dialog.confirm_button)
		count+=1
		await process_frame
	ck(count>0 and review()==null,"actual confirmation pages complete")

func reveal_fusion(window: RefCounted) -> void:
	var sealed: Dictionary=window.last_result.get("filled",{}).get("fusion_result",{})
	ck(not sealed.get("revealed",true) and not sealed.has("caption"),"commit mounts the card back without disclosing the result")
	var card: Node2D=window._scene.find_child("SkillFusionResultCard",true,false)
	if not ck(card!=null and card.source_nodes.has(1644),"original skill result has its own card button"):return
	var button: Control=card.source_nodes[1644].get_meta("source_button")._input_area
	if not ck(button.is_visible_in_tree(),"closed skill result can be tapped"):return
	tap(button)
	if window._fusion_result.get("success",false) and OS.has_environment("TWILIGHT_SOURCE523_IMAGES"):
		var reel: Node2D=card.find_child("SkillFusionCandidateReel",true,false)
		ck(not sealed.has("candidate_icons") and reel!=null and int(reel.get_meta("skill_reel_icons",0))>0 and reel.is_visible_in_tree(),"the first touch mounts and plays real candidate slots")
		if reel!=null and reel.has_meta("source_project_player"):ck(reel.get_meta("source_project_player").playback_status().clip=="Fx_Roultte_Start","the candidate strip plays the authored clip")
	await create_timer(1.3).timeout
	ck(window.last_result.filled.fusion_result.get("revealed",false),"actual card tap reveals the committed skill result")

func reveal_success(overlay: RefCounted) -> Dictionary:
	if not ck(overlay.is_skill() and overlay.results.size()==1 and not overlay.is_revealed(0),
			"the original skill result page opens with one sealed card"):return {}
	var located: Dictionary=overlay._locate(overlay._cells,overlay._cell_out,"Panel/Card_00/Btn_Card")
	if not ck(located.get("ok",false),"the authored result cell owns the reveal button"):return {}
	var node: Node2D=located.player.source_nodes[located.offset]
	var button: Control=node.get_meta("source_button")._input_area
	if not ck(button.is_visible_in_tree(),"the sealed result accepts an actual touch"):return {}
	tap(button)
	await create_timer(1.3).timeout
	if not ck(overlay.is_revealed(0),"only the touched skill result reveals"):return {}
	var shown: Dictionary=overlay._locate(overlay._cells,overlay._cell_out,"Panel/Card_00/Text_Card_Name")
	if ck(shown.get("ok",false),"the result caption exists in the original scene"):
		var caption: Node2D=shown.player.source_nodes[shown.offset]
		ck(caption.is_visible_in_tree() and caption.has_meta("source_text") \
			and caption.get_meta("source_text").original_options.text==overlay.results[0].name,
			"revealing shows the awarded skill name")
	return overlay.results[0]

func fusion() -> void:
	if not ck(RAW.identity().get("source_sha256")==RAW.SOURCE_SHA,"verified fusion definitions"):return
	ck(w.get("tj_coupons")==null,"the TJ coupon runtime is removed")
	var books: Dictionary=w.skill_cards523._book_items()
	if not ck(books.has(ICE_SPIKE_CARD),"original ice spike book"):return
	var input: int=books[ICE_SPIKE_CARD]
	if not ck(INV.commit(w,[{"item_class_id":input,"amount":1,"bless_raw":1,"enchant":0}],
			{"kind":"twilight_debug_catalog","initial_level_origin":"twilight_debug_default_zero"}),"separate exact physical skill book saved"):return
	var book_uid: String=uid_of(input)
	if not ck(not book_uid.is_empty(),"physical skill book ownership checked"):return
	var cards: Array=[]
	cards.resize(25)
	cards.fill(ICE_SPIKE_CARD)
	var acquisition: Dictionary=w.skill_cards523.acquire(cards)
	if not ck(acquisition.get("ok",false) and w.skill_cards523.spare(ICE_SPIKE_CARD)==24,
			"the regular card owner keeps the first card and exposes 24 duplicates"):return
	var card_key: String=w.skill_cards523.CARD_PREFIX+str(ICE_SPIKE_CARD)
	var hud: Node=w.hud
	hud.open_skill_cards()
	await process_frame
	var window: Variant=hud.original_main_ui_controller._feature_windows.get("skill_cards")
	if not ck(window!=null and window.is_open(),"real HUD opens the authored skill card window"):return
	if not press(window,"Nd_SkillCard_Tab/Btn_Compose_Off"):return
	await process_frame
	ck(hidden(window,"SkillCard_Tab_Compose/Nd_Fail_History") and hidden(window,SKILL_WINDOW.COMPOSE_INFO+"Nd_Reward")
		and not window.has_method("_fail_history") and not window.has_method("reward_progress"),
		"the removed 실패 이력 조회 and TJ 실패 횟수 / 보상 받기 are not shown")
	var name: String=str(w.item_instances[book_uid].name)
	w.ui_preferences.item_locks[name+"@@@"+book_uid]=true
	var locked: Dictionary=window._slot_tap(0,{"physical_id":book_uid})
	ck(not locked.get("ok",false) and window.registered.is_empty(),"a locked physical book cannot register")
	w.ui_preferences.item_locks.erase(name+"@@@"+book_uid)
	ck(not window._slot_tap(0,{"physical_id":book_uid}).get("ok",false) and window.registered.is_empty(),
		"an unlocked spellbook is also separate from duplicate cards")
	if not press(window,SKILL_WINDOW.COMPOSE_INFO+"Btn_Auto"):return
	if not ck(window.registered=={card_key:8},"AUTO registration uses the original eight-card rule"):return
	var compose_button: String=SKILL_WINDOW.COMPOSE_INFO+"Btn_Compose"
	var durable: String=FileAccess.get_sha256(w.save_path())
	if not press(window,compose_button):return
	var dialog: Variant=review()
	if not ck(is_instance_valid(dialog),"synthesis opens a review"):return
	tap(dialog.cancel_button);await process_frame
	ck(review()==null and FileAccess.get_sha256(w.save_path())==durable and w.skill_cards523.spare(ICE_SPIKE_CARD)==24
		and STACK.proof(w,book_uid).get("remaining")==1,"cancellation preserves the duplicate cards, book and save")

	var rng_before: int=seed_for(false,10000)
	w.skill_cards523.rng.state=rng_before
	w.equipment_collections.test_save_writer=refuse
	if not press(window,compose_button):return
	ck(window.refresh().get("ok",false),"repaint while the review is open keeps the quote usable")
	await accept_review()
	w.equipment_collections.test_save_writer=Callable()
	ck(not rejected.is_empty() and window._fusion_result.is_empty() and w.skill_cards523.spare(ICE_SPIKE_CARD)==24
		and w.skill_cards523.rng.state==rng_before and FileAccess.get_sha256(w.save_path())==durable,"refused write never presents or consumes the staged result")
	if not press(window,compose_button):return
	await accept_review()
	await reveal_fusion(window)
	var failure: Dictionary=window.last_result.get("filled",{}).get("fusion_result",{})
	ck(failure.get("member")==SKILL_WINDOW.FUSION_CARD and failure.get("success",true)==false and failure.get("caption")=="재료 8장 소멸","committed failure displays the authored result panel")
	ck(await opaque_caption(window,"재료 8장 소멸"),"actual failure label remains visible and opaque")
	ck(w.skill_cards523.spare(ICE_SPIKE_CARD)==16 and not rejected.has("tj_coupons523"),"failure spends eight and records no TJ history")
	if not press(window,compose_button):return
	ck(window._fusion_result.is_empty() and w.skill_cards523.spare(ICE_SPIKE_CARD)==16,"result confirmation returns to compose without another attempt")

	if not press(window,SKILL_WINDOW.COMPOSE_INFO+"Btn_Auto"):return
	w.skill_cards523.rng.state=seed_for(true,10000)
	if not press(window,compose_button):return
	await accept_review()
	var overlay: RefCounted=hud.original_main_ui_controller.feature_window("fusion_result")
	if not ck(overlay!=null and overlay.is_open(),"committed success opens the original skill result page"):return
	var card: Dictionary=await reveal_success(overlay)
	if not ck(card.get("spell_class_id",0)>0,"committed result resolves the actual awarded spell"):return
	ck(w.skill_cards523.spare(ICE_SPIKE_CARD)==8 and w.skill_cards523.copies(int(card.card_id))==1
		and STACK.proof(w,book_uid).get("remaining")==1,"success spends eight duplicates and awards one skill card, keeping the book")
	if not press(overlay,"Nd_TopMenu/Btn_Close"):return
	ck(not overlay.is_open() and window.is_open() and window._scene.visible,
		"closing the result makes the existing synthesis window interactive again")
	w._load_game(true)
	ck(w.skill_cards523.spare(ICE_SPIKE_CARD)==8 and w.skill_cards523.copies(int(card.card_id))==1
		and STACK.proof(w,book_uid).get("remaining")==1 and w.get("tj_coupons")==null,
		"restart preserves the card, spare quantities and unaffected spellbook")
