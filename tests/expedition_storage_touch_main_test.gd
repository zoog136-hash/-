extends "res://tests/field_ui52_main_test.gd"
## Run in fresh XDG directories with the selected 523 tables and UI52.
## Simulate capacity on the standard bag projection, not by swapping its
## answer. The assigned order intentionally disagrees with dictionary order.
const Bag=preload("res://scripts/ui/lineage_inventory_ui.gd")
var w
func run()->void:
	if FileAccess.file_exists("user://twilight_v20_save.json") or OS.get_environment("XDG_DATA_HOME").is_empty():
		quit(2)
		return
	root.size=Vector2i(2048,919)
	w=load("res://Main.tscn").instantiate()
	root.add_child(w)
	current_scene=w
	w.set_process(false)
	w.save_timer=-100000
	if check(QA.enter_game(w),"Main"):
		w.player.set_physics_process(false)
		w.field_population.set_process(false)
		w._clear_monsters()
		await QA.wait_for_aden_source(self,w)
		await frames()
		await inspect()
	print("STORAGE_UI_RESULT ",JSON.stringify({"checks":checks,"failures":failures}))
	w.queue_free()
	await frames(3)
	quit(0 if failures.is_empty() else 1)

func inspect()->void:
	var rt=w.expedition_local
	var capacity=Bag._slot_capacity_memo
	await verify_storage(rt)
	Bag._slot_capacity_memo=capacity

func open_storage_view(ui,h):
	if not await click(ui._menu_scene,"open_menu"):return null
	# 인형 탐험 opens from 마법인형 > 탐험 (no menu tile beside it).
	check(h.workspace.find_child("MenuTile_expedition",true,false)==null,"no 인형 탐험 tile")
	var tile=h.workspace.find_child("MenuTile_마법인형",true,false)
	if not check(is_instance_valid(tile),"마법인형 tile"):return null
	h.menu_scroll_view.ensure_control_visible(tile)
	await frames()
	await tap(center(tile))
	await frames()
	if not await click(ui._change_window._scene,"_explore_requested"):return null
	var view=ui.feature_window("doll_explore")
	if not check(is_instance_valid(view) and view.is_open(),"doll explore"):return null
	return view

func verify_storage(rt)->void:
	var ui=w.hud.original_main_ui_controller
	var h=w.hud
	var cat=w.get_expedition_catalog()
	var first="166594:1:0"
	var second="166604:1:0"
	if not check(not cat.record("ItemClass",166604).is_empty(),"original box"):return
	rt.state.storage={first:1,second:2}
	rt.state.storage_order=[second,first]
	if not check(w._save_game(true)==OK,"save fixture"):return
	w._load_game(true)
	await frames()
	var view=await open_storage_view(ui,h)
	if not is_instance_valid(view):return
	if not await click(view._scene,"_storage"):return
	if not check(view.popup=="storage","original storage"):return
	if not await click(view._scene,"_close_popup"):return
	check(rt.state.storage.size()==2,"cancel")
	if not await click(view._scene,"_storage"):return
	var native:Dictionary=view.last_result.get("filled",{}).get("popup_fill",{})
	if not check(native.get("items")==2 and native.get("pictures")==2,"two original item icons"):return
	var before=w.inventory.duplicate(true)
	var stale=rt.withdraw_all({second:1},[second])
	check(not stale.ok and rt.state.storage.size()==2 and before==w.inventory,"stale preview")
	var slots=h.lineage_inventory_ui
	var old_limit=slots._slot_capacity()
	var count=slots._project_entries(w.inventory,w.item_instances,w.ui_preferences.get("item_locks",{}),{},{}).size()
	var order_before=rt.state.storage_order.duplicate()
	var old=rt.state.duplicate(true)
	old.erase("storage_order")
	rt.state=old.duplicate(true)
	Bag._slot_capacity_memo=count+1
	var denied=rt.withdraw_all(rt.state.storage.duplicate(),[])
	check(not denied.ok and rt.state==old and w.inventory==before,"ambiguous legacy prefix preserved")
	rt.state.storage_order=order_before
	var hash_before=FileAccess.get_sha256(w.save_path())
	Bag._slot_capacity_memo=count
	if not await click(view._scene,"_take_storage"):return
	check(view.popup=="storage" and before==w.inventory and rt.state.storage.size()==2 and FileAccess.get_sha256(w.save_path())==hash_before,"full bag unchanged")
	Bag._slot_capacity_memo=count+1
	w.equipment_collections.test_save_writer=refuse
	if not await click(view._scene,"_take_storage"):return
	w.equipment_collections.test_save_writer=Callable()
	check(view.popup=="storage" and before==w.inventory and rt.state.storage.size()==2 and FileAccess.get_sha256(w.save_path())==hash_before,"atomic save failure")
	var rev=int(rt.state.revision)
	if not await click(view._scene,"_take_storage"):return
	Bag._slot_capacity_memo=old_limit
	check(view.popup=="" and rt.state.storage.size()==1 and int(rt.state.storage.get(first,-1))==1 and rt.state.storage_order==[first],"only oldest slot taken")
	check(rt.state.revision==rev+1 and w.inventory.get(rt.inventory_name(second))==2,"one publication")
	var paid_hash=FileAccess.get_sha256(w.save_path())
	view._take_storage()
	check(paid_hash==FileAccess.get_sha256(w.save_path()) and rt.state.revision==rev+1,"repeat ignored")
	w._load_game(true)
	await frames()
	check(rt.state.storage.size()==1 and int(rt.state.storage.get(first,-1))==1 and rt.state.storage_order==[first] and w.inventory.get(rt.inventory_name(second))==2,"reload retains partial")
	h._navigate("성물")
	await frames()
	if not check(ui.change_window_is_open(),"relic catalog"):return
	if not await click(ui._change_window._scene,"_pray_requested"):return
	view=ui.feature_window("holy_altar")
	if not check(view!=null and view.is_open(),"original altar"):return
	if not await click(view._scene,"_storage"):return
	if not check(view.popup=="storage","shared popup"):return
	if not await click(view._scene,"_take_storage"):return
	check(rt.state.storage.is_empty() and w.inventory.get(rt.inventory_name(first))==1,"same storage, no box opening")
	if not await click(view._scene,"_storage"):return
	check(view.last_result.filled.popup_fill.items==0,"empty list")
	if not await click(view._scene,"_close_popup"):return
	w._load_game(true)
	await frames()
	check(rt.state.storage.is_empty() and w.inventory.get(rt.inventory_name(first))==1 and w.inventory.get(rt.inventory_name(second))==2,"no duplication on re-entry")

	var state=rt.state.duplicate(true)
	state.storage={first:1}
	state.storage_order=[first,first]
	check(not rt.validate(state).is_empty(),"duplicate order rejected")
	state.storage_order=[second]
	check(not rt.validate(state).is_empty(),"absent key rejected")
	var opened=rt.open_box(first,-1,rt.inventory_name(first))
	check(opened.ok and not rt.state.storage.is_empty() and rt.state.storage_order.size()==rt.state.storage.size(),"new deposits tracked")
	var saved=rt.state.storage_order.duplicate()
	var saved_totals=rt.state.storage.duplicate()
	var invalid=rt.state.duplicate(true)
	invalid.storage_order="unknown"
	check(not rt.validate(invalid).is_empty(),"wrong order type refused")
	w._load_game(true)
	await frames()
	check(rt.state.storage_order==saved and not w.inventory.has(rt.inventory_name(first)),"opened box and order persist")
	for id in saved:
		check(int(rt.state.storage[id])==int(saved_totals[id]),"opened rewards preserved")
	rt.state.erase("storage_order")
	var previous=rt.state.storage.duplicate()
	var paid=rt.withdraw_all(previous,[])
	check(paid.ok and rt.state.storage.is_empty(),"unordered legacy withdrawal when all fit")
	for id in previous:
		check(int(w.inventory.get(rt.inventory_name(id),0))>=int(previous[id]),"legacy reward included")

func refuse(_path:String,_payload:Dictionary)->Error:
	return ERR_CANT_CREATE
