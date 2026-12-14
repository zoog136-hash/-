extends "res://tests/expedition_storage_touch_main_test.gd"
## Repeat the same all-or-nothing and legacy/FIFO cases from the dispatch
## tab. The local box action is separate from the authored acquisition.
var use_collection=false

func open_storage_view(ui,h):
	if not await click(ui._menu_scene,"open_menu"):return null
	var tile=h.workspace.find_child("MenuTile_변신",true,false)
	if not check(is_instance_valid(tile),"change tile"):return null
	h.menu_scroll_view.ensure_control_visible(tile)
	await frames()
	await tap(center(tile))
	if not check(ui.change_window_is_open(),"original change screen"):return null
	if use_collection:
		if not await click(ui._change_window._scene,"_collection_requested"):return null
		if not await click(h,"_tab_requested",["dispatch"]):return null
	else:
		if not await click(ui._change_window._scene,"_dispatch_requested"):return null
	var view=ui.feature_window("card_dispatch")
	if not check(is_instance_valid(view) and view.is_open() and view.deck==1,"original dispatch"):return null
	return view

func inspect()->void:
	await super.inspect()
	if not failures.is_empty():return
	var rt=w.expedition_local
	var h=w.hud
	var ui=h.original_main_ui_controller
	h._close_workspace()
	await frames()
	var key="166604:1:0"
	rt.state.storage={key:2}
	rt.state.storage_order=[key]
	if not check(w._save_game(true)==OK,"box fixture"):return
	use_collection=true
	var view=await open_storage_view(ui,h)
	if not is_instance_valid(view):return
	if not await click(view._scene,"_storage"):return
	var before=rt.state.duplicate(true)
	var disk=FileAccess.get_sha256(w.save_path())
	for mode in ["cancel","fail","confirm"]:
		if not await click(view._scene,"_dispatch_item",[key]):return
		var dialog=h.get_node_or_null("Root/TwilightConfirmation")
		if not check(is_instance_valid(dialog) and dialog._scene.source_member=="UI/CommonUi/Common_MessageBox.csb","box review"):return
		if mode=="fail":w.equipment_collections.test_save_writer=refuse
		await tap(center(dialog.cancel_button if mode=="cancel" else dialog.confirm_button))
		w.equipment_collections.test_save_writer=Callable()
		await frames()
		if mode!="confirm":
			check(before==rt.state and disk==FileAccess.get_sha256(w.save_path()),"no box loss "+mode)
	check(int(rt.state.revision)==int(before.revision)+1 and int(rt.state.storage.get(key,0))==1,"one box committed")
	var rewards=rt.state.storage.duplicate()
	var order=rt.state.storage_order.duplicate()
	if not await click(view._scene,"_close_popup"):return
	w._load_game(true)
	await frames()
	check(rt.state.storage_order==order and rt.state.storage.size()==rewards.size(),"exact box FIFO and slot count persist")
	for id in rewards:
		check(rt.state.storage.has(id) and int(rt.state.storage[id])==int(rewards[id]),"each opened box reward persists "+str(id))
	h._close_workspace()
	await frames()
	use_collection=false
	view=await open_storage_view(ui,h)
	if not is_instance_valid(view):return
	var original=OS.get_environment("TWILIGHT_SOURCE523_UI_ICONS")
	OS.set_environment("TWILIGHT_SOURCE523_UI_ICONS","user://missing/icons")
	var pressed=await click(view._scene,"_storage")
	OS.set_environment("TWILIGHT_SOURCE523_UI_ICONS",original)
	check(pressed and h.active_section=="expedition" and h.workspace.find_child("ExpeditionOpenBox",true,false)!=null,"missing original preserves local actions")
