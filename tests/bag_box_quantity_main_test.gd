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
	ck(BATCH.limit(3,spec,1)==3 and BATCH.limit(300,spec,1)==300,"limits")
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
		ck(reason.is_empty() and policy.total(bag,index)==100*policy.scale+1,"opening above capacity still counts every unit")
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
	var stock: int=1 if OS.get_cmdline_user_args().has("--last-box") else maxi(10,qty)
	if not ck(qty in [1,10,40] and qty<=stock,"boundary quantity") or not _issue(NORMAL_BOX,stock):return false
	var cap: int=world._carrying_capacity()
	var scale: int=world.carried_weight.scale
	# Derive the net weight independently from the actual reward IDs,
	# including the consumed box. One silver arrow is half a hundredth.
	var definitions: Script=preload("res://scripts/resources/current523_definition_rows.gd")
	var delta: int=2*(int(definitions.row("ItemClass",629).Weight)+8*int(definitions.row("ItemClass",320802).Weight)-int(definitions.row("ItemClass",NORMAL_BOX).Weight))
	var target: int=cap*scale-delta*qty
	var room: int=target-world._inventory_weight_units()
	# #337 is delivered by this fixture as individual physical equipment.
	# Hundreds of those arrows alone can already exceed all 312 bag slots.
	# Use an original non-ammo grant for coarse adjustment before the final
	# half-hundredth, leaving real room for every new earring.
	for id: int in [320802,629,239,313,385,702]:
		if room%702<200:break
		var unit:=2*int(definitions.row("ItemClass",id).Weight)
		if unit<=0:continue
		for n in range(1,40):
			if unit*n>room or (room-unit*n)%702>=200:continue
			if not _issue(id,n):return false
			room-=unit*n
			break
	if not ck(room%702<200,"room for actual reward slots"):return false
	@warning_ignore("integer_division")
	var potions: int=room/702
	var silver: int=room%702+int(over)
	if not _issue(233,potions) or (silver>0 and not _issue(337,silver)):return false
	var start: int=world._inventory_weight_units()
	if not ck(start==target+int(over),"actual fractional carry setup"):return false
	if not await open_bag_button():return false
	var before: String=_save_hash()
	var earrings:=_amount(629)
	var scrolls:=_amount(320802)
	var state: int=world.rng.state
	await _bag_action(NORMAL_BOX)
	var popup: RefCounted=_controller().drop_confirm_popup()
	if stock==1:
		ck(popup==null or not popup.is_open(),"no quantity prompt on last box")
	else:
		if not ck(popup!=null and popup.is_open(),"bag quantity dialog"):return false
		if qty>=10:await key(popup,"Btn_Max")
		if not ck(popup.count()==qty,"requested quantity"):return false
		await key(popup,"Btn_Select")
	for frame: int in 12:await process_frame
	ck(before!=_save_hash() and _amount(NORMAL_BOX)==stock-qty and world._inventory_weight_units()==cap*scale+int(over),"full reward above or at capacity")
	ck(_amount(629)==earrings+qty and _amount(320802)==scrolls+8*qty and state==world.rng.state,"exact grants without a draw")
	reload_inventory()
	return ck(_amount(NORMAL_BOX)==stock-qty and world._inventory_weight_units()==cap*scale+int(over),"receipt balance and weight on reload")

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
	var bulk:bool="--bulk-box" in OS.get_cmdline_user_args()
	var stock:=40 if bulk else 3
	var qty:=stock if bulk else 2
	if not _issue(SELECT_BOX,stock):return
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
			ck(_amount(SELECT_BOX)==stock and before==_save_hash(),"cancel choice leaves all boxes")
			continue
		var target: int=0
		for row: Dictionary in chooser._rows:
			if int(row.item_class_id)==CHOICE_ID:target=int(row.entity_id)
		if not _pick(target):return
		# Nd_Amount of the same window sets how many boxes 모두 확인 (N) opens.
		ck(chooser.count==1 and _ok_text(chooser)=="모두 확인 (1)","one box by default: "+_ok_text(chooser))
		await key(chooser,"Nd_Amount/Btn_Max" if bulk else "Nd_Amount/Btn_10")
		ck(chooser.count==stock and _ok_text(chooser)=="모두 확인 (%d)" % stock and before==_save_hash() and _amount(SELECT_BOX)==stock,"stock cap and no provisional charge")
		var popup: RefCounted=_controller().drop_confirm_popup()
		if not bulk:
			await key(chooser,"Nd_Amount/Btn_Reset")
			ck(chooser.count==1,"초기화 goes back to one box")
			await key(chooser,"Nd_Amount/Btn_1")
			ck(chooser.count==2,"+1 adds a box")
			await key(chooser,"Nd_Amount/Btn_Self")
			popup=_controller().drop_confirm_popup()
			if not ck(popup!=null and popup.is_open() and chooser.is_open(),"직접입력 opens the original keypad over the choice"):return
			await key(popup,"Btn_No_3")
			await key(popup,"Btn_Select")
			ck(not popup.is_open() and chooser.is_open() and chooser.count==3 and before==_save_hash(),"the typed count comes back to the choice")
			await key(chooser,"Nd_Amount/Btn_Reset")
			await key(chooser,"Nd_Amount/Btn_1")
		ck(chooser.count==qty,"copies of one choice")
		if action=="cancel_count":
			await _press("Btn_Cancel")
			ck(_amount(SELECT_BOX)==stock and before==_save_hash(),"cancel count leaves all boxes")
			continue
		if action=="save_failed":
			denied.clear()
			world.equipment_collections.test_save_writer=save_denied
		var publishes: int=world.hud_publish_counts.full
		await _press("Btn_OK")
		for frame: int in 4:await process_frame
		world.equipment_collections.test_save_writer=Callable()
		ck(not chooser.is_open() and (popup==null or not popup.is_open()),"no second chooser and no second quantity window")
		if action=="save_failed":
			ck(not denied.is_empty() and _amount(SELECT_BOX)==stock and _amount(CHOICE_ID)==0 and before==_save_hash(),"failed choice transaction unchanged")
			reload_inventory()
			await process_frame
			before=_save_hash()
			state=world.rng.state
		else:
			var delta: int=world.hud_publish_counts.full-publishes
			ck(delta<=1,"one final HUD publication")
			print("SHOP_LIST_BENCH ",JSON.stringify({"scope":"box.physical_choice","count":qty,"hud_full":delta}))
	ck(_amount(SELECT_BOX)==stock-qty and _amount(CHOICE_ID)==qty and _amount(181063)==0 and state==world.rng.state,"one reward repeated, no random draw")
	reload_inventory()
	ck(_amount(SELECT_BOX)==stock-qty and _amount(CHOICE_ID)==qty and _amount(181063)==0,"exact repeated selection survives reload")
	completed_choices=true

func _ok_text(chooser: RefCounted) -> String:
	var found: Dictionary=POPUP.NamedTree.locate(chooser._scene,chooser._out,"Btn_OK/Normal/Label")
	var node: Variant=found.player.source_nodes.get(found.offset) if found.get("ok",false) else null
	return str(node.get_meta("source_text").original_options.text) if is_instance_valid(node) and node.has_meta("source_text") else "?"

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
					if mode=="weighted":await weighted_max()
					elif mode.is_empty():
						await installed()
						ck(completed_choices and completed_normal,"both installed bag paths completed")
						await opened_during_combat(142653)
					else:
						ck(await boundary(int(mode),OS.get_cmdline_user_args().has("--one-over")),"boundary completed")
		world.queue_free()
		await process_frame
	OS.remove_logger(logger)
	for err in logger.errors:ck(false,err)
	print("BAG_BOX_QUANTITY_RESULT ",JSON.stringify(PRESENCE.partial({"checks":checks,"failures":failures},mounted,"installed original bag and quantity touch")))
	quit(0 if failures.is_empty() else 1)

func weighted_max() -> void:
	const BOX:=323843
	world.field_population.set_process(false)
	world.player.set_physics_process(false)
	world._clear_monsters()
	world.level=85
	DROP.rotate_ended_dates=true
	if not _issue(BOX,40) or not await open_bag_button():return
	var held:=_proof(BOX)
	if not ck(not held.is_empty(),"weighted receipt"):return
	var owned:Dictionary=STACK.proof(world,held.uid)
	var spec:Dictionary=STACK.profile(owned.record).spec
	if not ck(spec.kind in ["source_weighted_bag","mixed_rewards_bag"],"actual random pool"):return
	var stream:=RandomNumberGenerator.new()
	stream.seed=world.rng.seed
	stream.state=world.rng.state
	var expected:Dictionary={}
	var job:int=STACK.current_class(world)
	for i in 40:
		var result:=USE_RULE.select_rewards(spec,job,stream,int(world.ui_preferences.get("patch523_reward_bag_draw_count",1)))
		if not ck(result.ok,"independent draw"):return
		for row:Dictionary in result.rewards:
			var key:int=row.item_class_id
			expected[key]=expected.get(key,_amount(key))+int(row.amount)
	# Preview the same independent rolls at a full bag. Even consuming
	# the last box cannot accommodate multiple distinct new stone stacks.
	var bag: Control=world.hud.lineage_inventory_ui
	var limits:=preload("res://scripts/ui/lineage_inventory_ui.gd")
	var initial:int=limits._slot_capacity_memo
	var state:int=world.rng.state
	var saved:=_save_hash()
	var balances:Dictionary=world.inventory.duplicate()
	limits._slot_capacity_memo=bag._project_entries(world.inventory,world.item_instances,world.ui_preferences.get("item_locks",{}),{},{}).size()
	await _bag_action(BOX)
	var rejected: RefCounted=_controller().drop_confirm_popup()
	if not ck(rejected!=null and rejected.is_open(),"full bag still offers MAX"):return
	await key(rejected,"Btn_Max")
	await key(rejected,"Btn_Select")
	for i in 120:
		if not world.has_meta(BATCH.PENDING):break
		await process_frame
	await _bag_action(BOX)
	rejected=_controller().drop_confirm_popup()
	if ck(rejected!=null and rejected.is_open() and rejected.count()==1,"one box at a full bag"):
		await key(rejected,"Btn_Select")
		var said:=str(world.hud.message_label.text)
		ck(said.contains("가방 공간 부족") and not said.contains("수량"),"one box is not told to reduce its quantity: "+said)
	limits._slot_capacity_memo=initial
	ck(expected.size()>1 and saved==_save_hash() and balances==world.inventory and world.rng.state==state,"no partial rewards, charge or RNG on shortage")
	await _bag_action(BOX)
	var popup: RefCounted=_controller().drop_confirm_popup()
	if not ck(popup!=null and popup.is_open(),"quantity for random box"):return
	await key(popup,"Btn_Max")
	ck(popup.count()==40,"full random stack")
	await key(popup,"Btn_Select")
	for i in 120:
		if not world.has_meta(BATCH.PENDING):break
		await process_frame
	ck(_amount(BOX)==0 and world.rng.state==stream.state,"exact debit and RNG")
	for id:int in expected:ck(_amount(id)==expected[id],"expected reward "+str(id))
	reload_inventory()
	ck(_amount(BOX)==0,"weighted reload")
	for id:int in expected:ck(_amount(id)==expected[id],"persisted reward "+str(id))

## Every hit rolls on world.rng. A batch spread over frames was refused when
## one fell inside it: hundreds of boxes could not be opened in a fight.
func opened_during_combat(box: int) -> void:
	world.field_population.set_process(false)
	world.player.set_physics_process(false)
	world._clear_monsters()
	world.level=85
	DROP.rotate_ended_dates=true
	if not _issue(box,3000):return
	await _bag_action(box)
	var popup: RefCounted=_controller().drop_confirm_popup()
	if not ck(popup!=null and popup.is_open(),"quantity during combat"):return
	await key(popup,"Btn_Max")
	var count:int=popup.count()
	var hits:=[0]
	var fight:=func() -> void:
		if world.has_meta(BATCH.PENDING):hits[0]+=1;world.rng.randi()
	process_frame.connect(fight)
	await key(popup,"Btn_Select")
	for i in 1200:
		if not world.has_meta(BATCH.PENDING):break
		await process_frame
	process_frame.disconnect(fight)
	ck(hits[0]>0 and count>32,"combat rolled inside the opening: %d hits, %d boxes" % [hits[0],count])
	ck(_amount(box)==3000-count,"%d boxes opened in a fight: %d left (%s)" % [count,_amount(box),str(world.hud.message_label.text)])
	var left:=_amount(box)
	reload_inventory()
	ck(_amount(box)==left,"opened boxes stay opened after a reload")
