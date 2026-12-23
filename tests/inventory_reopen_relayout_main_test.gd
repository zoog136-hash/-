extends SceneTree
## The original 523 bag kept after close (source_main_inventory_view park):
## a reopen after the bag changed shows exactly what a complete cold build of
## the same bag shows. New item kinds picked up while closed join the end of
## the acquisition order: only the changed lines are rebuilt (_relayout_lines);
## a change in the authored first line takes the full stage as before.
## Compared after every line has been mounted: the first line's assignments,
## every extra line, the layout key, the scroll range and every built slot's
## line, original slot, count and icon. Needs the private UI pack
## (--source523-pack); test-only bag edits are never saved.
const QA=preload("res://tests/qa_class_selection.gd")
const PRESENCE=preload("res://tests/pack_presence.gd")
var checks: int=0
var failures: Array[String]=[]
var world: Node
var view: Object

func check(ok: bool, label: String) -> void:
	checks+=1
	if not ok:
		failures.append(label)
		printerr("INVENTORY_RELAYOUT_FAIL: ",label)

func _initialize() -> void: call_deferred("run")

func toggle() -> void:
	world.hud.toggle_inventory()
	for i: int in range(3):await process_frame

## Opens the bag and lets the opening lines finish, then reads every line.
func shown() -> Dictionary:
	await toggle()
	for i: int in range(40):await process_frame
	# Scroll through every line so each one is built, then back to the top.
	var content: Node2D=view._scroll_content
	var steps: int=view._lines.size()+2
	for step: int in range(steps):
		content.position.y=clampf(view._scroll_top-view.ROW_PITCH*float(step),view._scroll_bottom,view._scroll_top)
		view._sync_lines()
		await process_frame
	var slots: Array=[]
	for reference: String in view._hits:
		var hit: Dictionary=view._hits[reference]
		var texture: Variant=hit.get("texture")
		slots.append([reference,int(hit.get("row",0)),int(hit.slot_project_offset),int((hit.owned_row as Dictionary).get("amount",-1)),(texture as Texture2D).get_size() if texture is Texture2D else hit.get("native_icon_scene")!=null])
	slots.sort()
	var result: Dictionary={"assignments":view._authored_assignments.duplicate(),"lines":view._lines.duplicate(true),"layout":view._layout,
		"scroll":[view._scroll_top,view._scroll_bottom],"slots":slots}
	content.position.y=view._scroll_top
	await toggle()
	return result

func compare(reopened: Dictionary, cold: Dictionary, label: String) -> void:
	for key: String in cold:
		check(reopened[key]==cold[key],"%s: %s equals a cold build (%s / %s)" % [label,key,str(reopened[key]).left(200),str(cold[key]).left(200)])

func cold() -> Dictionary:
	view.invalidate_cache()
	var result: Dictionary=await shown()
	return result

func run() -> void:
	var source: String=FileAccess.get_file_as_string("res://scripts/ui/original_ui/source_main_inventory_view.gd")
	check(source.contains("func _relayout_lines(") and source.contains("not _relayout_lines(model,keys)"),"a kept bag whose lines changed reopens through the per-line relayout")
	world=load("res://Main.tscn").instantiate()
	root.add_child(world)
	check(QA.enter_game(world),"actual Main entry")
	await QA.wait_for_aden_source(self,world)
	world.save_timer=-100000
	world.max_hp=999999;world.hp=999999
	world.death_recovery.state=world.death_recovery.fresh()
	# Quickslot AUTO potions would drink between the reopen and the cold
	# snapshot (a count difference unrelated to the bag view).
	for slot: Variant in world.quickslots:
		if slot is Dictionary:(slot as Dictionary)["auto"]=false
	var ids: Array=world.catalog_item_by_source_id.keys()
	ids.sort()
	var at: int=0
	while at<ids.size() and world.inventory.size()+world.item_instances.size()<120:
		world._grant_playtest_catalog_variant(str(ids[at]),2)
		at+=7
	world._update_hud()
	for i: int in range(30):await process_frame
	var controller: Object=world.hud.original_main_ui_controller
	view=controller.get("_inventory_view") if controller!=null else null
	await toggle()
	if view==null or not view.is_open():
		print("INVENTORY_RELAYOUT_RESULT ",JSON.stringify(PRESENCE.partial({"checks":checks,"failures":failures,"mounted":false},false,"original bag window")))
		quit(0 if failures.is_empty() else 1)
		return
	await toggle()
	# 1. New kinds picked up while closed (appended): only changed lines rebuild.
	var before: int=int(view.stats.relayouts)
	var stages: int=int(view.stats.stages)
	for k: int in range(3):
		world._grant_playtest_catalog_variant(str(ids[at]),1)
		at+=7
	world._update_hud()
	for i: int in range(5):await process_frame
	var reopened: Dictionary=await shown()
	check(int(view.stats.relayouts)==before+1 and int(view.stats.stages)==stages,"new kinds picked up while closed reopen by relayout, not a full stage")
	compare(reopened,await cold(),"new kinds picked up")
	# 2. Only counts changed: the existing patch path.
	var name: String=str(world.inventory.keys()[0])
	world.inventory[name]=int(world.inventory[name])+1
	world._update_hud()
	for i: int in range(5):await process_frame
	reopened=await shown()
	compare(reopened,await cold(),"count changed")
	# 3. An item of the first line used up: the first line is built
	# again like any other (#2113), not the whole window; the picture is compared.
	stages=int(view.stats.stages)
	before=int(view.stats.relayouts)
	var first: String=str(view._authored_assignments.values()[0]) if not view._authored_assignments.is_empty() else ""
	var first_name: String=first.get_slice("@@@",0)
	if world.inventory.has(first_name) and not "@@@" in first:
		world.inventory.erase(first_name)
		world._update_hud()
		for i: int in range(5):await process_frame
		reopened=await shown()
		check(int(view.stats.relayouts)==before+1 and int(view.stats.stages)==stages,"a changed first line reopens by relayout too")
		compare(reopened,await cold(),"first line changed")
	print("INVENTORY_RELAYOUT_RESULT ",JSON.stringify({"checks":checks,"failures":failures,"mounted":true,"stats":view.stats}))
	world.queue_free();await process_frame
	quit(0 if failures.is_empty() else 1)
