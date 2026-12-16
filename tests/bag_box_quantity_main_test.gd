extends "res://tests/box_open_name_main_test.gd"
const BATCH = preload("res://scripts/loot/box_open_quantity.gd")
const POPUP = preload("res://scripts/ui/original_ui/source_main_drop_popup.gd")
const USE_RULE = preload("res://scripts/loot/patch523_item_use.gd")

const TOP_MENU = preload("res://scripts/ui/original_ui/source_main_menu_bindings.gd")
var completed_choices := false
var completed_normal := false

# An interrupted GDScript method can return to its caller without failing the
# process. Capture the error and also require both end-of-flow checkpoints.
class ScriptErrors extends Logger:
	var guard := Mutex.new()
	var errors: Array[String] = []
	func _log_error(fn: String, file: String, line: int, code: String, reason: String, _editor: bool, kind: int, _traces: Array[ScriptBacktrace]) -> void:
		if kind != ERROR_TYPE_SCRIPT:return
		guard.lock()
		errors.append("%s:%d %s: %s" % [file,line,fn,reason if not reason.is_empty() else code])
		guard.unlock()

# No substitute art. With no pack exercise the real keypad bindings against
# a blank host, then compare Main's reward selector with repeated single rolls.
class Controls extends RefCounted:
	var bindings: Dictionary
	func scene_of(_member: String,spec: Dictionary,_out: Dictionary) -> Dictionary:
		bindings=spec
		return {"ok":true,"scene":Node2D.new()}

func keypad() -> void:
	var popup:=POPUP.new()
	var controls:=Controls.new()
	popup._pack=RefCounted.new()
	popup._tree=controls
	var accepted: Array=[]
	var accept: Callable=func(amount: int) -> void: accepted.append(amount)
	ck(popup.open(world.hud,"",0,3,accept,false,true).get("handled",false) and popup.count()==1,"keypad defaults to one")
	controls.bindings.Btn_No_9.activate.call()
	ck(popup.count()==3,"cap to exact selected stack")
	controls.bindings.Btn_Cancel.activate.call()
	ck(accepted.is_empty() and not popup.is_open(),"cancel does not consume")
	popup.open(world.hud,"",0,3,accept,false,true)
	controls.bindings.Btn_No_2.activate.call()
	controls.bindings.Btn_Select.activate.call()
	controls.bindings.Btn_Select.activate.call()
	ck(accepted==[2],"one callback for the typed amount")

func rolls() -> void:
	var fixed: Dictionary={"item_class_id":1,"amount":8,"entity_type_id":1}
	var spec: Dictionary={"kind":"guaranteed_bag","rewards":[fixed]}
	var actual:=RandomNumberGenerator.new()
	var single:=RandomNumberGenerator.new()
	actual.seed=321
	single.seed=321
	ck(BATCH.limit(3,spec,1)==3 and BATCH.limit(300,spec,1)==BATCH.MAX_OPENINGS,"limits")
	var guaranteed: Dictionary=BATCH.roll(spec,1,actual,1,3)
	ck(guaranteed.ok and guaranteed.rewards[0].amount==24 and fixed.amount==8,"three guaranteed rewards, source untouched")
	spec.kind="mixed_rewards_bag"
	spec.source_probability_denominator=10000000
	spec.rewards.append({"item_class_id":2,"amount":1,"entity_type_id":0,"probability_raw":4000000})
	spec.rewards.append({"item_class_id":3,"amount":2,"entity_type_id":0,"probability_raw":6000000})
	var expected: Dictionary={}
	for n: int in 7:
		for reward: Dictionary in USE_RULE.select_rewards(spec,1,single,3).rewards:
			expected[reward.item_class_id]=expected.get(reward.item_class_id,0)+reward.amount
	var mixed: Dictionary=BATCH.roll(spec,1,actual,3,7)
	var totals: Dictionary={}
	for reward: Dictionary in mixed.rewards:totals[reward.item_class_id]=reward.amount
	ck(actual.state==single.state and totals==expected and totals[1]==56 and totals.size()==3,"seven independent openings, three draws per box")
	ck(BATCH.limit(9,{"approx_reusable":true},1)==1 and BATCH.limit(9,{"source_complex_card_reward":true},1)==1,"reusable and grouped cards keep their original rule")

func weight_contract() -> void:
	var policy:=preload("res://scripts/loot/carried_weight523.gd").new()
	policy.reset({"mode":"twilight_estimate","source_units_denominator":351,"points_numerator":3})
	policy.register({"name":"silver","source_item_class_id":337,"source_weight":1})
	var index: Dictionary={"silver":1,"normal":1,"empty":0}
	var text:=preload("res://scripts/ui/use_refusal_text.gd")
	for qty: int in [1,10]:
		var bag: Dictionary={"normal":99,"empty":10,"silver":200}
		ck(policy.box_refusal(bag,index,100,qty).is_empty(),"exact capacity includes a stack of 200 silver arrows once")
		bag.silver+=1
		var reason: String=policy.box_refusal(bag,index,100,qty)
		ck(reason.contains("무게 한도 초과 · %d개 개봉 시 100.005/100" % qty),"one more arrow remains visible")
		ck(text.item(reason)==reason and text.scoped(reason,"item")==reason,"projected total survives refusal mapping")
	ck(text.item("무게 한도 초과 · 상자 보존")=="무거워서 사용할 수 없습니다.","other generic weight refusals unchanged")

# Optional original pack regression. Use one fresh isolated profile per case:
# --box-boundary=1 or --box-boundary=10, optionally with --one-over.
# With --last-box also check the one remaining physical box (no keypad).
func boundary(qty: int,over: bool) -> bool:
	world.field_population.set_process(false)
	world.player.set_physics_process(false)
	world._clear_monsters()
	world.level=85
	DROP.rotate_ended_dates=true
	var stock: int=1 if OS.get_cmdline_user_args().has("--last-box") else 10
	if not ck(qty in [1,10] and qty<=stock,"boundary quantity") or not _issue(NORMAL_BOX,stock):return false
	var cap: int=world._carrying_capacity()
	var scale: int=world.carried_weight.scale
	# Derive the net weight independently from the actual reward IDs,
	# including the consumed box. One silver arrow is half a hundredth.
	var definitions: Script=preload("res://scripts/resources/current523_definition_rows.gd")
	var delta: int=2*(int(definitions.row("ItemClass",629).Weight)+8*int(definitions.row("ItemClass",320802).Weight)-int(definitions.row("ItemClass",NORMAL_BOX).Weight))
	var target: int=cap*scale-delta*qty
	var room: int=target-world._inventory_weight_units()
	@warning_ignore("integer_division")
	var potions: int=room/702
	var silver: int=room%702+int(over)
	if not _issue(233,potions) or (silver>0 and not _issue(337,silver)):return false
	var start: int=world._inventory_weight_units()
	if not ck(start==target+int(over),"actual fractional carry setup"):return false
	if not await open_bag_button():return false
	var before: String=_save_hash()
	var inventory: Dictionary=world.inventory.duplicate(true)
	var state: int=world.rng.state
	await _bag_action(NORMAL_BOX)
	var popup: RefCounted=_controller().drop_confirm_popup()
	if stock==1:
		ck(popup==null or not popup.is_open(),"no quantity prompt on last box")
	else:
		if not ck(popup!=null and popup.is_open(),"bag quantity dialog"):return false
		if qty==10:await key(popup,"Btn_Max")
		if not ck(popup.count()==qty,"requested quantity"):return false
		await key(popup,"Btn_Select")
	for frame: int in 12:await process_frame
	if over:
		var notice: String=str(_notice().get("text",""))
		ck(notice.contains("무게 한도 초과 · %d개 개봉 시 %d.005/%d" % [qty,cap,cap]),"original HUD reports fractional excess: "+notice)
		ck(notice.contains("수량을 줄여" if qty>1 else "가방을 비워"),"quantity-specific recovery")
		ck(before==_save_hash() and world.inventory==inventory and _amount(NORMAL_BOX)==stock and state==world.rng.state,"refusal keeps inventory, save and RNG")
	else:
		ck(before!=_save_hash() and _amount(NORMAL_BOX)==stock-qty and world._inventory_weight_units()==cap*scale,"exact fit granted")
	reload_inventory()
	return ck(_amount(NORMAL_BOX)==(stock if over else stock-qty) and world._inventory_weight_units()==(start if over else cap*scale),"same receipt balance and weight on reload")

func key(popup: RefCounted, label: String) -> void:
	var found: Dictionary=POPUP.NamedTree.locate(popup._scene,popup._out,label)
	var base: Variant=found.player.source_nodes.get(found.offset) if found.get("ok",false) else null
	var button: Control=base.get_meta("source_button")._input_area if is_instance_valid(base) and base.has_meta("source_button") else null
	if ck(is_instance_valid(button),"original quantity button "+label):tap(point(button))
	await process_frame

func open_bag_button() -> bool:
	if world.hud.original_inventory_is_open():return true
	var scene: Variant=_controller()._menu_scene
	if not ck(is_instance_valid(scene),"real top menu mounted"):return false
	var node: Variant=scene.source_nodes.get(TOP_MENU.INVENTORY)
	if not ck(is_instance_valid(node) and node.has_meta("source_button"),"inventory button bound"):return false
	var button: Control=node.get_meta("source_button")._input_area
	if not ck(is_instance_valid(button) and button.is_visible_in_tree(),"inventory touch enabled"):return false
	tap(point(button))
	await process_frame
	return ck(world.hud.original_inventory_is_open(),"HUD inventory button opens bag")

func reload_inventory() -> void:
	var previous: Dictionary=world.inventory
	var saved: String=_save_hash()
	world._load_game(true)
	ck(not saved.is_empty() and not is_same(previous,world.inventory) and not world.source_save_blocked,"save actually replaced inventory on load")

func inspect_box(id: int) -> bool:
	var owned: Dictionary=_proof(id)
	var view: RefCounted=_controller()._inventory_view
	var ref: String=owned.name+"@@@"+owned.uid
	var slot: Control=view._hits.get(ref,{}).get("control")
	if not ck(is_instance_valid(slot),"visible original box slot"):return false
	world.hud.pointer_transfer.reset_tap_history()
	world.hud.lineage_inventory_ui.disarm_item_action()
	tap(point(slot))
	await process_frame
	if not ck(view._detail_reference==ref and is_instance_valid(view._detail_area),"original detail button for selected box"):return false
	var art: Node2D=view._detail_scene.source_nodes[view.DETAIL_ICON]
	if not ck(art.is_visible_in_tree() and art.get_meta("source_display_color",Color.TRANSPARENT).a8>0,"drawn original detail icon"):return false
	tap(point(view._detail_area))
	await process_frame
	var tip: RefCounted=_controller().item_tooltip()
	if not ck(tip!=null and tip.is_open() and str(tip.get("reference"))==ref and _proof(id)==owned,"detail without opening box"):return false
	await key(tip,"Repair_On/Button")
	return ck(not tip.is_open(),"detail closes on use")

func selection_quantity() -> void:
	if not _issue(SELECT_BOX,3):return
	if not await open_bag_button():return
	var before: String=_save_hash()
	var state: int=world.rng.state
	for action: String in ["cancel_choice","cancel_count","save_failed","accept"]:
		if action=="cancel_choice":
			if not await inspect_box(SELECT_BOX):return
		else:await _bag_action(SELECT_BOX)
		var chooser: RefCounted=_model()
		if not ck(chooser!=null and chooser.is_open() and chooser._rows.size()>=2,"reward choice before quantity"):return
		if action=="cancel_choice":
			await _press("Btn_Cancel")
			ck(_amount(SELECT_BOX)==3 and before==_save_hash(),"cancel choice leaves all boxes")
			continue
		var target: int=0
		for row: Dictionary in chooser._rows:
			if int(row.item_class_id)==CHOICE_ID:target=int(row.entity_id)
		if not _pick(target):return
		await _press("Btn_OK")
		for frame: int in 4:await process_frame
		var popup: RefCounted=_controller().drop_confirm_popup()
		if not ck(not chooser.is_open() and popup!=null and popup.is_open() and popup.count()==1,"original quantity after a single choice"):return
		await key(popup,"Btn_No_9")
		ck(popup.count()==3 and before==_save_hash() and _amount(SELECT_BOX)==3,"stock cap and no provisional charge")
		await key(popup,"Btn_Minus")
		ck(popup.count()==2,"two copies of one choice")
		if action=="cancel_count":
			await key(popup,"Btn_Cancel")
			ck(_amount(SELECT_BOX)==3 and before==_save_hash(),"cancel count leaves all boxes")
			continue
		if action=="save_failed":
			denied.clear()
			world.equipment_collections.test_save_writer=save_denied
		var publishes: int=world.hud_publish_counts.full
		await key(popup,"Btn_Select")
		world.equipment_collections.test_save_writer=Callable()
		ck(not chooser.is_open() and not popup.is_open(),"no second chooser")
		if action=="save_failed":
			ck(not denied.is_empty() and _amount(SELECT_BOX)==3 and _amount(CHOICE_ID)==0 and before==_save_hash(),"failed choice transaction unchanged")
			reload_inventory()
			await process_frame
			before=_save_hash()
			state=world.rng.state
		else:
			var delta: int=world.hud_publish_counts.full-publishes
			ck(delta<=1,"one final HUD publication")
			print("SHOP_LIST_BENCH ",JSON.stringify({"scope":"box.physical_choice","count":2,"hud_full":delta}))
	ck(_amount(SELECT_BOX)==1 and _amount(CHOICE_ID)==2 and _amount(181063)==0 and state==world.rng.state,"one reward repeated, no random draw")
	reload_inventory()
	ck(_amount(SELECT_BOX)==1 and _amount(CHOICE_ID)==2 and _amount(181063)==0,"exact repeated selection survives reload")
	completed_choices=true

func installed() -> void:
	world.field_population.set_process(false)
	world.player.set_physics_process(false)
	world._clear_monsters()
	world.level=85
	DROP.rotate_ended_dates=true
	await selection_quantity()
	if not _issue(NORMAL_BOX,3):return
	var before: String=_save_hash()
	await _bag_action(NORMAL_BOX)
	var popup: RefCounted=_controller().drop_confirm_popup()
	if not ck(popup!=null and popup.is_open() and popup.count()==1,"real bag opens quantity"):return
	await key(popup,"Btn_No_9")
	ck(popup.count()==3,"typed upper bound")
	await key(popup,"Btn_Minus")
	ck(popup.count()==2,"decrement")
	await key(popup,"Btn_Plus")
	ck(popup.count()==3,"increment")
	await key(popup,"Btn_Minus")
	await key(popup,"Btn_Max")
	ck(popup.count()==3,"maximum button")
	await key(popup,"Btn_No_2")
	ck(popup.count()==2,"a digit after Max replaces the batch size")
	await key(popup,"Btn_Plus")
	await key(popup,"Btn_No_1")
	ck(popup.count()==1,"a digit after plus replaces the batch size")
	await key(popup,"Btn_Cancel")
	ck(_amount(NORMAL_BOX)==3 and before==_save_hash(),"cancel leaves selected stack and save untouched")
	await _bag_action(NORMAL_BOX)
	var held: Dictionary=_proof(NORMAL_BOX)
	var reference: String=held.name+"@@@"+held.uid
	# Lock/unlock each legitimately write the preferences synchronously in
	# headless Main. Isolate each following transaction's file comparison.
	world._set_item_locked(reference,true)
	ck(world._item_locked(held.name,held.uid) and _proof(NORMAL_BOX)==held,"locking kept the same stack")
	before=_save_hash()
	await key(popup,"Btn_Select")
	ck(_amount(NORMAL_BOX)==3 and before==_save_hash(),"locked between prompt and confirm")
	world._set_item_locked(reference,false)
	ck(not world._item_locked(held.name,held.uid) and _proof(NORMAL_BOX)==held,"unlocking kept the same stack")
	before=_save_hash()
	await _bag_action(NORMAL_BOX)
	var earrings: int=_amount(629)
	var scrolls: int=_amount(320802)
	await key(popup,"Btn_No_2")
	ck(popup.count()==2,"typed exact quantity")
	var rng_before: int=world.rng.state
	world.equipment_collections.test_save_writer=save_denied
	await key(popup,"Btn_Select")
	world.equipment_collections.test_save_writer=Callable()
	ck(not denied.is_empty() and _save_hash()==before and _proof(NORMAL_BOX)==held,"refused write keeps exact box stack and file")
	ck(_amount(629)==earrings and _amount(320802)==scrolls and world.rng.state==rng_before,"no provisional reward or random advance on failure")
	reload_inventory()
	await process_frame
	await _bag_action(NORMAL_BOX)
	if not ck(popup.is_open(),"retry after reloading last committed save"):return
	await key(popup,"Btn_Max")
	await key(popup,"Btn_No_2")
	if not ck(popup.count()==2,"confirm exactly two after Max"):return
	await key(popup,"Btn_Select")
	ck(_amount(NORMAL_BOX)==1 and before!=_save_hash(),"two of three opened")
	ck(_amount(629)==earrings+2 and _amount(320802)==scrolls+16,"two complete reward sets")
	reload_inventory()
	ck(_amount(NORMAL_BOX)==1,"one remains after actual reload")
	ck(_amount(629)==earrings+2 and _amount(320802)==scrolls+16,"normal rewards survive reload")
	completed_normal=true

func run() -> void:
	var logger:=ScriptErrors.new()
	OS.add_logger(logger)
	var mounted: bool=SRC.identity().get("source_sha256")==SRC.SOURCE_SHA and IMG.selection_status().get("ready",false)
	if ck(not FileAccess.file_exists("user://twilight_v20_save.json"),"isolated profile"):
		root.size=Vector2i(2048,919)
		world=load("res://Main.tscn").instantiate()
		root.add_child(world)
		world.set_process(false)
		world.save_timer=-100000
		if ck(QA.enter_game(world),"real Main entry"):
			keypad()
			rolls()
			weight_contract()
			if "--require-box-ui" in OS.get_cmdline_user_args():ck(mounted,"required original UI and data")
			if mounted:
				# Main finishes binding the original HUD on a deferred frame.
				for frame in 120:
					if _controller()!=null and world.loading_readiness().get("ready",false):break
					await process_frame
				if ck(_controller()!=null and world.loading_readiness().get("ready",false),"original HUD ready"):
					var mode: String=""
					for arg in OS.get_cmdline_user_args():
						if arg.begins_with("--box-boundary="):mode=arg.get_slice("=",1)
					if mode.is_empty():
						await installed()
						ck(completed_choices and completed_normal,"both installed bag paths completed")
					else:
						ck(await boundary(int(mode),OS.get_cmdline_user_args().has("--one-over")),"boundary completed")
		world.queue_free()
		await process_frame
	OS.remove_logger(logger)
	for err in logger.errors:ck(false,err)
	print("BAG_BOX_QUANTITY_RESULT ",JSON.stringify(PRESENCE.partial({"checks":checks,"failures":failures},mounted,"installed original bag and quantity touch")))
	quit(0 if failures.is_empty() else 1)
