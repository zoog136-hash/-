extends "res://tests/box_open_name_main_test.gd"
const BATCH = preload("res://scripts/loot/box_open_quantity.gd")
const POPUP = preload("res://scripts/ui/original_ui/source_main_drop_popup.gd")
const USE_RULE = preload("res://scripts/loot/patch523_item_use.gd")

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

func key(popup: RefCounted, label: String) -> void:
	var found: Dictionary=POPUP.NamedTree.locate(popup._scene,popup._out,label)
	var base: Variant=found.player.source_nodes.get(found.offset) if found.get("ok",false) else null
	var button: Control=base.get_meta("source_button")._input_area if is_instance_valid(base) and base.has_meta("source_button") else null
	if ck(is_instance_valid(button),"original quantity button "+label):tap(point(button))
	await process_frame

func selection_quantity() -> void:
	if not _issue(SELECT_BOX,2):return
	var before: String=_save_hash()
	for cancel: bool in [true,false]:
		await _bag_action(SELECT_BOX)
		var popup: RefCounted=_controller().drop_confirm_popup()
		if not ck(popup!=null and popup.is_open(),"selection quantity keypad"):return
		await key(popup,"Btn_No_2")
		await key(popup,"Btn_Select")
		for i: int in 2:
			var chooser: RefCounted=_model()
			if not ck(chooser!=null and chooser.is_open() and chooser._rows.size()>=2,"a new chooser for each box"):return
			if i==1:
				ck(_amount(SELECT_BOX)==2 and before==_save_hash(),"first pick is provisional")
				if cancel:
					await _press("Btn_Cancel")
					ck(_amount(SELECT_BOX)==2 and before==_save_hash(),"cancel discards both picks")
					break
			if not await _pick(int(chooser._rows[i].entity_id)):return
			await _press("Btn_OK")
			for frame: int in 4:await process_frame
	ck(_amount(SELECT_BOX)==0 and _amount(181043)==1 and _amount(181063)==1,"two distinct intentional choices")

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
	await key(popup,"Btn_Cancel")
	ck(_amount(NORMAL_BOX)==3 and before==_save_hash(),"cancel leaves selected stack and save untouched")
	await _bag_action(NORMAL_BOX)
	var held: Dictionary=_proof(NORMAL_BOX)
	var reference: String=held.name+"@@@"+held.uid
	world.ui_preferences.get_or_add("item_locks",{})[reference]=true
	await key(popup,"Btn_Select")
	ck(_amount(NORMAL_BOX)==3 and before==_save_hash(),"locked between prompt and confirm")
	world.ui_preferences.item_locks.erase(reference)
	await _bag_action(NORMAL_BOX)
	await key(popup,"Btn_No_2")
	await key(popup,"Btn_Select")
	ck(_amount(NORMAL_BOX)==1 and before!=_save_hash(),"two of three opened")
	world._load_game(true)
	ck(_amount(NORMAL_BOX)==1,"one remains after actual reload")

func run() -> void:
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
			if mounted:await installed()
		world.queue_free()
		await process_frame
	print("BAG_BOX_QUANTITY_RESULT ",JSON.stringify(PRESENCE.partial({"checks":checks,"failures":failures},mounted,"installed original bag and quantity touch")))
	quit(0 if failures.is_empty() else 1)
