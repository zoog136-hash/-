extends SceneTree
## The original 523 제작 window kept after close (source_main_production_window
## _parked): reopening shows the same window updated in place, and what it
## shows equals a complete cold build after the bag changed while it was
## closed (materials gained, materials spent, another recipe selected).
## Compared: every visible original text, the listed recipe order, each
## mounted row's 제작 가능 / favourite / selected state, the selected recipe and
## its count. Needs the private UI pack (--source523-pack); without it only the
## rule text is checked. Test-only bag edits are never saved.
const QA=preload("res://tests/qa_class_selection.gd")
const SCENE=preload("res://scripts/ui/original_ui/sprite_scene.gd")
var checks: int=0
var failures: Array[String]=[]
var world: Node
var controller: Object

func check(ok: bool, label: String) -> void:
	checks+=1
	if not ok:
		failures.append(label)
		printerr("PRODUCTION_REOPEN_FAIL: ",label)

func _initialize() -> void: call_deferred("run")

func window() -> Object:
	return controller.production_window() if controller!=null and controller.has_method("production_window") else null

## What the open window shows.
func snapshot() -> Dictionary:
	var w: Object=window()
	var texts: Array=[]
	if w!=null and is_instance_valid(w._scene):
		for node: Node in w._scene.find_children("*","",true,false):
			if not node is CanvasItem or not (node as CanvasItem).is_visible_in_tree():continue
			if node.has_meta("source_text"):texts.append(str(node.get_meta("source_text").original_options.text))
			elif node.has_meta("source_bitmap_text"):texts.append(str(node.get_meta("source_bitmap_text")._options.text))
	texts.sort()
	var rows: Array=[]
	for index: Variant in w._item_rows:
		var row: Node2D=w._item_rows[index]
		if is_instance_valid(row):rows.append([int(index),str(row.get_meta("recipe_id","")),bool(row.get_meta("row_ok",false)),bool(row.get_meta("row_favorite",false)),bool(row.get_meta("row_chosen",false))])
	rows.sort()
	var last: Dictionary=w.last_result.duplicate()
	last.erase("pictures")
	last.erase("reused_rows")
	return {"texts":texts,"ids":w._item_ids.duplicate(),"rows":rows,"last":last,"selected":w.selected(),"count":w.count()}

func open_window() -> Dictionary:
	var result: Dictionary=controller.try_open_production_window(world)
	for i: int in range(3):await process_frame
	return result

func close_window() -> void:
	controller.close_production_window()
	world.hud._close_workspace()
	for i: int in range(3):await process_frame

## The same state built cold: drop the kept window, open fresh, then close
## (keeping that fresh window so the next reopen starts from it).
func cold_snapshot() -> Dictionary:
	window().discard_parked()
	await open_window()
	var shown: Dictionary=snapshot()
	await close_window()
	return shown

func compare(reopened: Dictionary, cold: Dictionary, label: String) -> void:
	for key: String in cold:
		check(reopened.get(key)==cold.get(key),"%s: %s equals a cold build (reopened %s / cold %s)" % [label,key,str(reopened.get(key)).left(240),str(cold.get(key)).left(240)])

func materials_of_selected() -> Array:
	var w: Object=window()
	var quote: Dictionary=world._craft_quote(w.selected(),1)
	var names: Array=[]
	for row: Dictionary in w._material_rows(world,quote):
		if not str(row.get("item","")).is_empty():names.append(str(row.item))
	return names

func kept_count() -> int:
	return SCENE._scoped_trees.size()+SCENE._released_parts.size()

## What closed windows leave is given back by itself (phone 2622: 11,896 nodes).
func given_back(rows: int) -> void:
	var w: Object=window()
	await open_window()
	await close_window()
	var kept: WeakRef=weakref(w._parked)
	check(kept.get_ref()!=null,"the window is kept for its minute")
	w._parked_until=0
	var started: int=Time.get_ticks_msec()
	while kept.get_ref()!=null and Time.get_ticks_msec()-started<20000:await process_frame
	check(kept.get_ref()==null and w._parked==null,"and freed after it without being opened again")
	await open_window()
	check(w.is_open() and snapshot().ids.size()==rows,"it opens as before")
	# A minute without a window gives the scene records back, none earlier.
	var idle: RefCounted=controller._idle_release
	idle._checked=0
	idle.step(controller)
	check(kept_count()>0,"an open window keeps the scene records")
	await close_window()
	world.hud.toggle_inventory()
	for i: int in range(5):await process_frame
	idle.step(controller,idle._last_open+idle.IDLE_MSEC-1)
	check(kept_count()>0,"they stay within the minute")
	started=Time.get_ticks_msec()
	while idle._due and Time.get_ticks_msec()-started<20000:
		idle.step(controller,idle._last_open+idle.IDLE_MSEC)
		await process_frame
	check(kept_count()==0 and controller.inventory_is_open(),"and go after it while the bag is open")
	check(controller._pack.texture_cache_resident_bytes()==0 and controller._inventory_view._scene.is_visible_in_tree(),"with the windows' pictures; the open bag holds its own")
	world.hud.toggle_inventory()
	await open_window()
	check(snapshot().ids.size()==rows,"and the window opens from the pack again")
	await close_window()
	# The map loading screen gives all of it back before the new map is built.
	kept=weakref(w._parked)
	var seen: Array=[]
	var moved: Dictionary=await load("res://scripts/boot/dungeon_loading.gd").run(world,func() -> Dictionary:
		seen.assign([w._parked==null,kept_count()])
		return {"ok":true})
	for i: int in range(3):await process_frame
	check(moved.get("ok",false) and seen==[true,0] and kept.get_ref()==null,"a map move frees them first: "+str(seen))
	await open_window()
	controller.release_closed_windows()
	check(w.is_open() and snapshot().ids.size()==rows,"an open window is left alone")
	await close_window()

func run() -> void:
	var source: String=FileAccess.get_file_as_string("res://scripts/ui/original_ui/source_main_production_window.gd")
	check(source.contains("func discard_parked(") and source.contains("return _stage(true)"),"a kept window reopens through the in-place refresh")
	world=load("res://Main.tscn").instantiate()
	root.add_child(world)
	check(QA.enter_game(world),"actual Main entry")
	await QA.wait_for_aden_source(self,world)
	world.save_timer=-100000
	world.max_hp=999999;world.hp=999999
	world.death_recovery.state=world.death_recovery.fresh()
	controller=world.hud.original_main_ui_controller
	var opened: Dictionary=await open_window()
	if window()==null or not opened.get("ok",false):
		print("PRODUCTION_REOPEN_RESULT ",JSON.stringify({"checks":checks,"failures":failures,"mounted":false}))
		quit(0 if failures.is_empty() else 1)
		return
	var w: Object=window()
	var first: Dictionary=snapshot()
	await close_window()
	check(not w.is_open() and is_instance_valid(w._parked) and not w._parked.visible,"closing keeps the window hidden and not open")
	# 1. Unchanged bag.
	var before: int=w.reopens
	await open_window()
	check(w.reopens==before+1 and w.is_open(),"reopening uses the kept window")
	compare(snapshot(),first,"unchanged")
	await close_window()
	# 2. Materials of the shown recipe gained while closed.
	var gained: Array=materials_of_selected()
	for name: String in gained:world.inventory[name]=int(world.inventory.get(name,0))+50
	world._update_hud()
	await open_window()
	var reopened: Dictionary=snapshot()
	await close_window()
	compare(reopened,await cold_snapshot(),"materials gained")
	# 3. The same materials spent while closed.
	for name: String in gained:
		world.inventory[name]=maxi(0,int(world.inventory.get(name,0))-50)
		if int(world.inventory[name])==0:world.inventory.erase(name)
	world._update_hud()
	await open_window()
	reopened=snapshot()
	await close_window()
	compare(reopened,await cold_snapshot(),"materials spent")
	# 4. Another recipe selected before closing.
	await open_window()
	if w._item_ids.size()>1:
		w._select(w._item_ids[1])
		for i: int in range(3):await process_frame
	await close_window()
	await open_window()
	reopened=snapshot()
	await close_window()
	compare(reopened,await cold_snapshot(),"another recipe selected")
	await given_back(first.ids.size())
	print("PRODUCTION_REOPEN_RESULT ",JSON.stringify({"checks":checks,"failures":failures,"mounted":true,"reopens":w.reopens,"materials":gained.size()}))
	world.queue_free();await process_frame
	quit(0 if failures.is_empty() else 1)
