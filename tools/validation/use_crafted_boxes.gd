extends "res://tests/bag_box_quantity_main_test.gd"
## Re-enter on the same isolated profile created by the two real recipes.
func run() -> void:
	root.size=Vector2i(2048,919)
	world=load("res://Main.tscn").instantiate()
	root.add_child(world)
	current_scene=world
	world.set_process(false)
	world.save_timer=-100000
	ck(QA.enter_game(world),"enter existing player")
	for frame in 120:
		if _controller()!=null and world.loading_readiness().get("ready",false):break
		await process_frame
	world.field_population.set_process(false)
	world.player.set_physics_process(false)
	world._clear_monsters()
	reload_inventory()
	await process_frame
	ck(_amount(361032)==0,"tickets spent")
	for id: int in [361052,361142]:
		await verify_box(id)
	world.queue_free()
	await process_frame
	print("BRIDGE_RESULT ",JSON.stringify({"checks":checks,"failures":failures.size()}))
	quit(0 if failures.is_empty() else 1)

func verify_box(id: int) -> void:
	var before: String=_save_hash()
	print("BRIDGE_STOCK ",id," ",_amount(id)," ",_proof(id).get("remaining",0))
	if not ck(_amount(id)==2 and _proof(id).get("remaining",0)==2,"two physical crafted boxes after reload"):return
	var policy:=preload("res://scripts/shop/market_removal_policy523.gd")
	var held: Dictionary=STACK.proof(world,_proof(id).uid)
	var rec: Dictionary=USE_RULE.action_record(world,held.record)
	var spec: Dictionary=STACK.NATIVE_FIELDS.full(rec).get("source_use_spec",{})
	var pending: Dictionary=STACK.selection_pending(world,_proof(id).uid,held,rec,spec)
	print("BRIDGE_PLAN ",id," ",spec.get("kind","none")," ",spec.get("activation_status","none")," ",pending.get("reason","")," ",spec.get("rewards",[]).size()," ",pending.get("choices",[]).size())
	for rid: int in policy._direct_contents(id):
		var cid:=int(STACK.PERIOD.canonical(rid))
		print("BRIDGE_SOURCE ",id," ",rid," canonical=",cid," blocked=",STACK.RETIRED_ITEMS.item(rid),"/",STACK.RETIRED_ITEMS.item(cid)," kept=",policy.kept_now(rid)," def=",not world.source_item_definition(cid).is_empty())
	if not await open_bag_button():return
	for confirm: bool in [false,true]:
		await _bag_action(id)
		var chooser: RefCounted=_model()
		print("BRIDGE_TAP ",id," ",_notice().get("text","")," ",chooser!=null and chooser.is_open())
		if not ck(chooser!=null and chooser.is_open() and chooser._rows.size()>=2,"multiple choices"):return
		var row: Dictionary=chooser._rows[0]
		var reward:=int(row.item_class_id)
		var stock:=_amount(reward)
		var n:=int(row.get("amount",1))*2
		print("BRIDGE_CHOICES ",id," rows=",chooser._rows.size()," first=",reward," expected=",n)
		if not _pick(int(row.entity_id)):return
		await _press("Btn_OK")
		for i in 4:await process_frame
		var popup: RefCounted=_controller().drop_confirm_popup()
		if not ck(not chooser.is_open() and popup!=null and popup.is_open() and popup.count()==1,"quantity after single choice"):return
		await key(popup,"Btn_No_2")
		ck(popup.count()==2 and _amount(id)==2 and _amount(reward)==stock,"no early consumption")
		await key(popup,"Btn_Select" if confirm else "Btn_Cancel")
		await process_frame
		if not confirm:
			ck(before==_save_hash() and _amount(id)==2 and _amount(reward)==stock,"cancel unchanged")
			continue
		for j: int in 10:await process_frame
		print("BRIDGE_PAID ",id," ",_notice().get("text","")," ",_amount(id)," ",_amount(reward)-stock)
		ck(_amount(id)==0 and _amount(reward)==stock+n,"one choice pays both boxes")
		reload_inventory()
		await process_frame
		print("BRIDGE_AFTER ",id," remaining=",_amount(id)," granted=",_amount(reward)-stock)
		ck(_amount(id)==0 and _amount(reward)==stock+n,"chosen reward after another reload")
