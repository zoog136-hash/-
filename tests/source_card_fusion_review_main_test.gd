extends "res://tests/source_option_awakening_main_test.gd"
## Disposable installed-pack Main. Register real duplicates on the original
## fusion page and touch the original quantity and confirmation controls.
const CARD_GAIN=preload("res://tests/helpers/card_gain.gd")
const MIX = preload("res://scripts/ui/original_ui/source_main_card_fusion_window.gd")
const REVIEW = preload("res://scripts/ui/original_ui/source_main_awakening_review.gd")
const TREE = preload("res://scripts/ui/original_ui/source_main_named_tree.gd")
const POINTS = preload("res://scripts/cards/source_fusion_points523.gd")
const MILEAGE = MIX.P+"Nd_CardMix/Nd_Mileage_Reward/"

class FusionReviewWorld extends "res://scripts/potion_feedback_world.gd":
	var fusion_requests: Array[Dictionary]=[]
	func _on_card_fusion_requested(category: String, grade: String, count: int=1, selection: Array[String]=[]) -> void:
		fusion_requests.append({"category":category,"grade":grade,"count":count,"selection":selection.duplicate()})
		super._on_card_fusion_requested(category,grade,count,selection)

func keypad_tap(popup: RefCounted, path: String) -> void:
	var hit: Dictionary = TREE.locate(popup._scene,popup._out,path)
	if check(hit.get("ok",false),"calculator has "+path): await _tap(_hit(hit.player.source_nodes[hit.offset]))

func _first_copy(page: RefCounted, suffix: String) -> Control:
	var list: Dictionary = page._list(page._scene,page._out,suffix)
	var entry: Dictionary = page._scrolls.get(list.get("key",""),{}).get("grid",{}).get("built",{}).get(0,{})
	if entry.is_empty(): return null
	var target: Dictionary = page._locate(entry.scene,entry.out,"Panel_Root/CB_Check")
	return _hit(target.player.source_nodes[target.offset]) if target.get("ok",false) else null

var _confirmed_fusion_usec: Dictionary={}

func _enter_fusion_world() -> Node:
	var w: Node=load("res://Main.tscn").instantiate()
	w.set_script(FusionReviewWorld)
	root.add_child(w)
	current_scene=w
	w.set_process(false)
	if not check(QA.enter_game(w),"normal Main entry"): w.queue_free(); return null
	await settle()
	w.player.set_physics_process(false)
	w.field_population.set_process(false)
	w.save_timer=-100000
	return w

func fusion() -> void:
	root.size=Vector2i(2048,919)
	var w: Node=await _enter_fusion_world()
	if w==null:return
	if "--mileage-only" not in OS.get_cmdline_user_args():
		for category: String in CARDS.CATEGORIES:
			await fusion_category(w,category)
	var ready_to_claim: bool=await fusion_overflow(w)
	w.queue_free()
	await settle()
	if not ready_to_claim:return
	w=await _enter_fusion_world()
	if w==null:return
	await claim_overflow(w)
	w.queue_free()
	await settle()

func fusion_category(w: Node, category: String) -> void:
	w.hud._close_workspace()
	var material: String=""
	for row: Dictionary in w.catalog_db[category]:
		if row.get("grade")=="고급":
			material=CARDS.card_id(row)
			if not material.is_empty(): break
	if not check(not material.is_empty(),"installed original fusion material for "+category): return
	w.card_draw_fusion.owned[category][material]=true
	var c: Node=w.hud.original_main_ui_controller
	var calls: Array[Dictionary]=w.fusion_requests
	calls.clear()
	for count: int in ([1,2] if category=="변신" else [1]):
		w.card_draw_fusion.spare[category]={material:count*4}
		w._update_hud()
		w.hud.open_card_fusion(category)
		await settle()
		var page: RefCounted=c.feature_window("card_fusion")
		if not check(is_instance_valid(page) and page.is_open(),"authored fusion page mounted"): break
		var before: Dictionary = _ledger(w)
		var rng: int = w.card_draw_fusion.rng.state
		var roster: Node2D = _node(page,MIX.P+"Nd_CardList/ListView")
		var stage: Node2D = _node(page,MIX.P+"Nd_CardMix/Nd_Card/ListView")
		check(roster!=null and stage!=null and roster.get_global_transform_with_canvas().origin.x>stage.get_global_transform_with_canvas().origin.x,"spare cards are right of the registered cards")
		check(page.last_result.filled.cards==1 and page._registered.is_empty(),"one spendable identity on the right and an empty center")
		await _tap(_first_copy(page,MIX.P+"Nd_CardList/ListView"))
		check(page._registered==[material] and _ledger(w)==before,"a right-hand touch registers that one copy without payment")
		await _tap(_first_copy(page,MIX.P+"Nd_CardMix/Nd_Card/ListView"))
		check(page._registered.is_empty() and _ledger(w)==before,"touching the registered card removes only that one copy")
		await _tap(_hit(_node(page,MIX.P+"Nd_CardMix/Btn_Auto")))
		check(page._registered.size()==count*4 and page._registered.all(func(id: String) -> bool:return id==material),"original auto button registers exactly the available duplicate groups")
		var request: Dictionary={"category":category,"grade":"고급","count":count,"selection":page._registered.duplicate()}
		await _tap(_hit(_node(page,MIX.P+"Nd_CardMix/Btn_Merge")))
		if count==2:
			var keypad: RefCounted=c.drop_confirm_popup()
			if not check(is_instance_valid(keypad) and keypad.is_open() and keypad.last_result.get("member")==keypad.KEYPAD,"batch opens Common_Calculator"): break
			await keypad_tap(keypad,"Btn_Cancel")
			check(calls.is_empty() and _ledger(w)==before and w.card_draw_fusion.rng.state==rng,"cancelling quantity preserves cards and RNG")
			await _tap(_hit(_node(page,MIX.P+"Nd_CardMix/Btn_Merge")))
			await keypad_tap(keypad,"Btn_Max")
			check(keypad.count()==2,"maximum follows available duplicates")
			await keypad_tap(keypad,"Btn_Select")
		var box: Node = w.hud.get_node_or_null("Root/TwilightConfirmation")
		if not check(is_instance_valid(box) and box.get_script()==REVIEW,"original Common_MessageBox for the selected quantity"): break
		check(calls.is_empty() and _ledger(w)==before and w.card_draw_fusion.rng.state==rng,"opening the review never rolls or pays")
		check(count>1 or str(box._pages[0]).contains("소모하시겠습니까?\n최초 획득 1장은 보존됩니다.\n실패하면"),"each sentence of the review has its own line: "+str(box._pages[0]))
		if count==1 and category=="변신":
			await _confirm(w.hud,true)
			check(calls.is_empty() and _ledger(w)==before and w.card_draw_fusion.rng.state==rng,"cancelling single fusion preserves duplicates")
			check(w._save_game(true)==OK,"isolated fusion balance is on disk before testing a refused save")
			await _tap(_hit(_node(page,MIX.P+"Nd_CardMix/Btn_Merge")))
			var disk: String=FileAccess.get_sha256(w.save_path())
			w.source_save_blocked=true
			await _confirm(w.hud,false)
			w.source_save_blocked=false
			check(calls==[request] and _ledger(w)==before and disk.length()==64 and FileAccess.get_sha256(w.save_path())==disk,"refused save restores the exact cards, RNG and disk bytes")
			check(page.is_open() and page._scene.is_visible_in_tree() and not w.hud.is_card_reveal_busy(),"a rejected commit leaves the fusion form operable")
			calls.clear()
		else:
			if count==2: check(box._pages[0].contains("8장"),"batch review discloses all eight materials")
			var setup: Node2D=page._scene
			await _confirm(w.hud,false)
			_confirmed_fusion_usec[category]=_touch_usec.back()
			check(calls==[request] and w.card_draw_fusion.rng.state!=rng and w.card_draw_fusion.owned[category].get(material,false),"one confirmed request executes the registered rolls and retains the owned card")
			var reveal: RefCounted=c.feature_window("fusion_result")
			if check(reveal!=null and reveal.is_open(),"original saved fusion results are presented"):
				check(reveal.results.size()==count,"the overlay presents one card per committed roll")
				for index: int in range(reveal.results.size()):
					check(not reveal.is_revealed(index),"the committed result waits for its card tap")
				check(page._scene==setup and not setup.is_visible_in_tree() and page._covered_by_reveal,"committed ownership does not rebuild the covered setup")
				var committed: Dictionary=_ledger(w)
				await _tap(_hit(_node(reveal,"Nd_ButtonSet/Btn_Open")))
				for frame: int in range(reveal.PER_PAGE+2):await process_frame
				for index: int in range(reveal.results.size()):
					check(reveal.is_revealed(index) or reveal._opening.has(index),"actual Main routes the native Open All button to each committed result")
				await _tap(_hit(_node(reveal,"Nd_TopMenu/Btn_Close")))
				check(not reveal.is_open(),"actual Main routes the native Close button to the result overlay")
				if reveal.is_open():reveal.close()
				await settle()
				check(page.is_open() and page._scene!=setup and page._scene.is_visible_in_tree() and page.last_result.filled.registered==0,"dismissing results refreshes the setup from the committed cards")
				check(_ledger(w)==committed,"dismissal cannot roll or consume again")

func _fusion_mileage(w: Node) -> RefCounted:
	w.hud.open_card_fusion("변신")
	await settle()
	var page: RefCounted=w.hud.original_main_ui_controller.feature_window("card_fusion")
	if not check(page!=null and page.is_open(),"original mileage form is mounted"):return null
	page._select_filter("희귀")
	await settle()
	return page

func _check_points(page: RefCounted, count: int) -> bool:
	var number: Node2D=_node(page,MILEAGE+"Label_Num")
	var cap: Node2D=_node(page,MILEAGE+"Label_Num_1")
	var text: Variant=number.get_meta("source_text",null) if is_instance_valid(number) else null
	var limit: Variant=cap.get_meta("source_text",null) if is_instance_valid(cap) else null
	var reward: Node2D=_node(page,MILEAGE+"Btn_Reward")
	return check(text!=null and number.is_visible_in_tree() and text.original_options.text=="%02d" % count
		and limit!=null and limit.original_options.text=="20" and (is_instance_valid(reward) and reward.is_visible_in_tree())==(count>=20),
		"the original form shows %d/20 and the correct claim visibility" % count)

func fusion_overflow(w: Node) -> bool:
	var cards: RefCounted=w.card_draw_fusion
	var material: String=""
	for row: Dictionary in w.catalog_db["변신"]:
		if row.get("grade")=="희귀":
			material=CARDS.card_id(row)
			if not material.is_empty():break
	if not check(not material.is_empty() and POINTS.reward(w,"변신","희귀").get("ok",false),"exact source material and point-reward pool are available"):return false
	cards.owned["변신"][material]=true
	cards.spare["변신"]={material:130}
	cards.pity["변신"]["희귀"]=18
	cards.credit_original_points("변신","희귀")
	w._update_hud()
	if not check(w._save_game(true)==OK,"save the isolated character at 19 points"):return false
	var page: RefCounted=await _fusion_mileage(w)
	if page==null:return false
	_check_points(page,19)
	var path: String=w.save_path()
	var original_sha: String=FileAccess.get_sha256(path)
	check(not w.claim_source_fusion_reward("변신","희귀").get("ok",false) and FileAccess.get_sha256(path)==original_sha,
		"the production owner refuses a claim at 19 without writing a save")
	var simulator:=RandomNumberGenerator.new()
	var failure_seed: int=-1
	for seed_value: int in range(100):
		simulator.seed=seed_value
		var failures_in_batch: int=0
		for attempt: int in range(10):
			if simulator.randi_range(0,9999)<CARDS.FUSION_WEIGHTS["희귀"]:break
			failures_in_batch+=1
			simulator.randi_range(0,cards.fusion_pools["변신"]["희귀"].size()-1)
		if failures_in_batch==10:
			failure_seed=seed_value
			break
	if not check(failure_seed>=0,"test seed yields ten ordinary failures with the real card pool"):return false
	var controller: Node=w.hud.original_main_ui_controller
	cards.rng.seed=failure_seed
	# The goal stops a batch: ten are asked for, one is missing, one is made.
	if not await _ask_batch(page,controller,19):return false
	if not await _confirm(w.hud,false):return false
	var reveal: RefCounted=controller.feature_window("fusion_result")
	var rolls: int=reveal.results.size() if reveal!=null and reveal.is_open() else 0
	print("SOURCE_FUSION_MILEAGE_CASE ",JSON.stringify({"before":19,"requested":10,"rolls":rolls,"after":cards.pity["변신"]["희귀"],"material_left":cards.spare["변신"].get(material,0)}))
	if not check(rolls==1,"a batch of 10 at 19 points stops at the goal after 1 roll (got %d)" % rolls):return false
	check(cards.pity["변신"]["희귀"]==20 and w.get("tj_coupons")==null and cards.source_card_receipts.is_empty(),"the failed roll reaches 20 points (no TJ history)")
	check(int(cards.spare["변신"].get(material,0))==126,"only the 4 copies of that roll are spent, the other 36 chosen ones stay")
	await _tap(_hit(_node(reveal,"Nd_TopMenu/Btn_Close")))
	if not check(not reveal.is_open(),"the touch closes the native fusion result"):return false
	_check_points(page,20)
	# Until the reward is received nothing more is fused.
	if not await _ask_batch(page,controller,20):return false
	var before: Dictionary=_ledger(w)
	var rng: int=cards.rng.state
	var sha: String=FileAccess.get_sha256(path)
	if not await _confirm(w.hud,false):return false
	reveal=controller.feature_window("fusion_result")
	check(reveal==null or not reveal.is_open(),"no fusion at 20 points while the reward waits")
	check(w.hud.message_label.text==w.FUSION_REWARD_WAITING,"the original reason is shown: "+w.hud.message_label.text)
	check(_ledger(w)==before and cards.rng.state==rng and cards.pity["변신"]["희귀"]==20 and FileAccess.get_sha256(path)==sha,"the refused fusion keeps cards, points, rolls and save")
	# A character from before that rule may hold 40 points: its next Main pays both.
	cards.pity["변신"]["희귀"]=40
	return check(w._save_game(true)==OK,"save the character with 40 unclaimed points of older days")

## Registers 40 copies and chooses the most, 10 fusions; the review is open then.
func _ask_batch(page: RefCounted, controller: Node, points: int) -> bool:
	await _tap(_hit(_node(page,MIX.P+"Nd_CardMix/Btn_Auto")))
	if not check(page._registered.size()==40 and page._can_fuse(),"the original auto control registers 40 copies at %d points" % points):return false
	await _tap(_hit(_node(page,MIX.P+"Nd_CardMix/Btn_Merge")))
	var keypad: RefCounted=controller.drop_confirm_popup()
	if not check(keypad!=null and keypad.is_open(),"the original quantity panel opens at %d points" % points):return false
	await keypad_tap(keypad,"Btn_Max")
	check(keypad.count()==10,"ten are available at %d points" % points)
	await keypad_tap(keypad,"Btn_Select")
	return true

func claim_overflow(w: Node) -> void:
	var cards: RefCounted=w.card_draw_fusion
	if not check(cards.pity["변신"]["희귀"]==40 and cards.source_card_receipts.is_empty(),"a newly entered Main restores the same character at 40 points"):return
	var page: RefCounted=await _fusion_mileage(w)
	if page==null:return
	_check_points(page,40)
	var controller: Node=w.hud.original_main_ui_controller
	# 실패 이력 조회 (TJ coupon failure records) was removed on 2026-12-08.
	var fail_history: Node2D=_node(page,MIX.P+"Nd_Fail_History")
	check((not is_instance_valid(fail_history) or not fail_history.is_visible_in_tree()) and not page.has_method("_fail_history"),"the removed 실패 이력 조회 is not shown")
	var path: String=w.save_path()
	var sha: String=FileAccess.get_sha256(path)
	# Each claim is proved by one more card copy; reward grants keep no receipt
	# row (user decision 2026-12-08).
	var cards_base: Dictionary=cards.export_state()
	w.background_transactions_enabled=true
	if not check(DirAccess.make_dir_absolute(path+".tmp")==OK,"force a write-open failure in the disposable profile"):return
	var claim: Control=_hit(_node(page,MILEAGE+"Btn_Reward"))
	var at: Vector2=_point(claim) if is_instance_valid(claim) else Vector2.ZERO
	await _tap(claim)
	w._finish_background_save(true)
	DirAccess.remove_absolute(path+".tmp")
	# The reward is given only with its save (a27cd436): a refused write leaves the
	# file, the points and every card as they were, and opens no result.
	check(FileAccess.get_sha256(path)==sha and cards.pity["변신"]["희귀"]==40 and JSON.stringify(cards.export_state())==JSON.stringify(cards_base) and w.hud.message_label.text.contains("저장"),
		"a refused write gives nothing, takes nothing and says so")
	var result: RefCounted=controller.feature_window("card_gacha_result")
	check(result==null or not result.is_open(),"a refused claim opens no result")
	await _tap(claim)
	w._finish_background_save(true)
	check(FileAccess.get_sha256(path)!=sha and cards.pity["변신"]["희귀"]==20 and CARD_GAIN.added(cards_base,cards.export_state())==1,"the same button then pays 20 points for one card")
	result=controller.feature_window("card_gacha_result")
	if not check(result!=null and result.is_open() and result.results.size()==1,"one original reward opens one result"):return
	_pointer(at,true)
	await process_frame
	_pointer(at,false)
	await settle()
	check(cards.pity["변신"]["희귀"]==20 and CARD_GAIN.added(cards_base,cards.export_state())==1,"another touch at the reward position cannot spend the next 20 under the result")
	check(w._save_game(true)==OK,"the debit and the reward are saved together")
	if result.is_open():await _tap(_hit(_node(result,"Nd_TopMenu/Btn_Close")))
	_check_points(page,20)
	await _tap(_hit(_node(page,MILEAGE+"Btn_Reward")))
	w._finish_background_save(true)
	check(cards.pity["변신"]["희귀"]==0 and CARD_GAIN.added(cards_base,cards.export_state())==2,"the next distinct claim costs 20 and grants one more card")
	if result.is_open():await _tap(_hit(_node(result,"Nd_TopMenu/Btn_Close")))
	_check_points(page,0)
	w._load_game(true)
	check(cards.pity["변신"]["희귀"]==0 and CARD_GAIN.added(cards_base,cards.export_state())==2 and w.get("tj_coupons")==null
		and not w.claim_source_fusion_reward("변신","희귀").get("ok",false),"both claims survive reload, with no TJ state and no third claim")

func run() -> void:
	var installed: bool=not OS.get_environment("TWILIGHT_SOURCE_UI").is_empty()
	# It writes its own character: never into a profile that already has one.
	if installed and check(not FileAccess.file_exists("user://twilight_v20_save.json"),"a disposable profile"):await fusion()
	print("SOURCE_CARD_FUSION_REVIEW_RESULT ",JSON.stringify(PRESENCE.skipped({"checks":_checks,"failures":_errors,"confirm_release_usec":_confirmed_fusion_usec},installed,"original fusion windows on actual Main")))
	quit(0 if _errors.is_empty() else 1)
