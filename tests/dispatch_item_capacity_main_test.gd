extends "res://tests/dispatch_storage_touch_main_test.gd"
func inspect()->void:
	var rt=w.expedition_local
	var h=w.hud
	var ui=h.original_main_ui_controller
	var key="3252:1:0"
	if not check(not w.inventory.has(rt.inventory_name(key)),"fixture needs a new slot"):return
	rt.state.storage={key:150}
	rt.state.storage_order=[key]
	if not check(w._save_game(true)==OK,"normal stack fixture"):return
	var view=await open_storage_view(ui,h)
	if not is_instance_valid(view):return
	if not await click(view._scene,"_storage"):return
	var bag=h.lineage_inventory_ui
	var capacity=Bag._slot_capacity_memo
	var count=bag._project_entries(w.inventory,w.item_instances,w.ui_preferences.get("item_locks",{}),{},{}).size()
	var before=rt.state.duplicate(true)
	var inventory=w.inventory.duplicate(true)
	var disk=FileAccess.get_sha256(w.save_path())
	for mode in ["cancel","full","reject","commit"]:
		if not await click(view._scene,"_dispatch_item",[key]):return
		var dialog=h.get_node_or_null("Root/TwilightConfirmation")
		if not check(is_instance_valid(dialog),"original review "+mode):return
		if mode=="full":Bag._slot_capacity_memo=count
		if mode=="commit":Bag._slot_capacity_memo=count+1
		if mode=="reject":w.equipment_collections.test_save_writer=refuse
		await tap(center(dialog.cancel_button if mode=="cancel" else dialog.confirm_button))
		w.equipment_collections.test_save_writer=Callable()
		Bag._slot_capacity_memo=capacity
		await frames()
		if mode!="commit":
			if not check(before==rt.state and w.inventory==inventory and disk==FileAccess.get_sha256(w.save_path()),"unchanged "+mode):return
	check(rt.state.storage.is_empty() and int(w.inventory.get(rt.inventory_name(key),0))==150,"one stack moved")
	w._load_game(true)
	await frames()
	check(rt.state.storage.is_empty() and int(w.inventory.get(rt.inventory_name(key),0))==150,"persists")
	# A full bag still accepts another payout into the same stack.
	rt.state.storage={key:3}
	rt.state.storage_order=[key]
	if not check(w._save_game(true)==OK,"second deposit"):return
	h._close_workspace()
	await frames()
	view=await open_storage_view(ui,h)
	if not is_instance_valid(view):return
	if not await click(view._scene,"_storage"):return
	if not await click(view._scene,"_dispatch_item",[key]):return
	var review=h.get_node_or_null("Root/TwilightConfirmation")
	if not check(is_instance_valid(review),"second confirmation"):return
	Bag._slot_capacity_memo=bag._project_entries(w.inventory,w.item_instances,w.ui_preferences.get("item_locks",{}),{},{}).size()
	await tap(center(review.confirm_button))
	Bag._slot_capacity_memo=capacity
	await frames()
	check(rt.state.storage.is_empty() and int(w.inventory.get(rt.inventory_name(key),0))==153,"existing stack fits a full bag")
