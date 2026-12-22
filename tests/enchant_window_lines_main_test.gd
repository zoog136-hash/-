extends SceneTree
## The enchant window builds the bag lines in view first and the others one
## per frame, and another scroll reuses the items already verified. With the
## original pack on actual Main: the finished page equals one built at once,
## the lines in view are never missing, a page replaced or closed half-way is
## left alone, and each scroll's list equals one built from nothing.
const QA=preload("res://tests/qa_class_selection.gd")
const PRESENCE=preload("res://tests/pack_presence.gd")
const SUPPLY=preload("res://scripts/loot/patch523_item_inventory.gd")
const STACK=preload("res://scripts/loot/current523_native_stack.gd")
const BOOK=preload("res://scripts/crafting/patch523_enhance_source_book.gd")
const RING: int=656
const SCROLLS: Array[int]=[226992,227002]
var checks: int=0
var failures: Array[String]=[]
var pack_ran: bool=false
var world: Node
var window: RefCounted
var names: Dictionary={}

func _initialize() -> void:run.call_deferred()

func ck(ok: bool, label: String) -> bool:
	checks+=1
	if not ok:
		failures.append(label)
		printerr("ENCHANT_WINDOW_LINES_FAIL ",label)
	return ok

func facts() -> void:
	var definition: Dictionary={"original_item":{"ID":5,"TestItem":false},"native_record":{"source_end_time_raw":1},
		"item_bonus":[{"bonus":{"ID":1,"BonusTypeID":2032,"Value":7}},{"bonus":{"ID":2,"BonusTypeID":44,"Value":9}}]}
	ck(BOOK.target_facts(definition,false)=={"original_item":definition.original_item,"item_bonus":[definition.item_bonus[0]],"native_record":{}},"only the equip group and the item row are kept")
	ck(BOOK.target_facts(definition,true).native_record==definition.native_record,"a use period keeps its record")

func rows(scroll: String) -> Array:
	return world._enhancement_candidates(world._scroll_kind(scroll),world._scroll_mode(scroll),scroll)

func frames(count: int) -> void:
	for i: int in count:await process_frame

## Every bag line: its place, shown texts and pictures.
func page() -> Array:
	var result: Array=[]
	var first: Node2D=window._row(window._scene,window._last_out,window.P_INV+"ScrollView_Item/Inventory_Slot_Set")
	for line: Node in first.get_parent().get_children():
		if line is Node2D and not line.is_queued_for_deletion():result.append([snappedf(line.position.y,0.01),drawn(line)])
	result.sort_custom(func(a: Array, b: Array) -> bool:return a[0]<b[0] or (a[0]==b[0] and str(a[1])<str(b[1])))
	return result

func drawn(node: Node) -> Array:
	var out: Array=[]
	if node is CanvasItem:
		out.append(["" if str(node.name).begins_with("@") else str(node.name),node.visible,node.position if node is Node2D else Vector2.ZERO,(node as CanvasItem).modulate,str(node.get_meta("source_text").source_lines) if node.has_meta("source_text") and node.get_meta("source_text") is Object else "",node.get_child_count()])
	for child: Node in node.get_children():out.append_array(drawn(child))
	return out

func original() -> void:
	world.gold=100000000
	var grants: Array=[{"item_class_id":RING,"amount":80,"bless_raw":1,"enchant":1}]
	for id: int in SCROLLS:grants.append({"item_class_id":id,"amount":20,"bless_raw":1,"enchant":0})
	if not ck(SUPPLY.commit(world,grants,{"kind":"qa_enchant_window_lines"}),"original rings and scrolls"):return
	for uid: String in world.item_instances:
		var proof: Dictionary=STACK.proof(world,uid)
		var id: int=int(proof.get("record",{}).get("source_item_class_id",0))
		if id in SCROLLS:names[id]=str(proof.record.name)
	ck(names.size()==SCROLLS.size() and world._save_game(true)==OK,"the bag is saved")
	for id: int in [SCROLLS[0],SCROLLS[1],SCROLLS[0]]:
		var warm: Array=rows(names[id])
		world._enhancement_rules.clear();world._enhancement_shown_rows.clear();world._enhancement_targets.clear()
		ck(warm.size()>=80 and var_to_str(rows(names[id]))==var_to_str(warm),"scroll %d lists the same as one built from nothing (%d)" % [id,warm.size()])
	var scroll: String=names[SCROLLS[0]]
	world.hud.open_enhancement(scroll,rows(scroll))
	window=world.hud.original_main_ui_controller.enchant_window()
	if not ck(window!=null and window.is_open(),"the original window opens"):return
	pack_ran=true
	var lines: int=ceili(window._candidates.size()/4.0)
	ck(page().size()>=window.lines_at_once and window._later_lines.size()==lines-window.lines_at_once,"the first lines are there at once, %d follow" % window._later_lines.size())
	await frames(lines+4)
	ck(window._later_lines.is_empty() and int(window.last_result.bag_pictures)==window._candidates.size(),"every line and picture follows")
	var later: Array=page()
	window.lines_at_once=1000
	window._restage()
	ck(window._later_lines.is_empty() and var_to_str(page())==var_to_str(later),"the finished page equals one built at once")
	window.lines_at_once=9
	# Scrolled down: the lines in view come first, also after a selection.
	window._bag.content.position.y=window._bag.top-window.ROW_PITCH*10.0
	window._restage()
	var built: Array=page().map(func(line: Array) -> float:return line[0])
	ck(range(9,18).all(func(line: int) -> bool:return line<lines and not window._later_lines.has(line)) and built.size()>=9 and window._later_lines.has(4),"a scrolled list builds what is in view: "+str(window._later_lines))
	await frames(2)
	window.select_target(str(window._candidates[41].target_id))
	await frames(lines+4)
	ck(window._later_lines.is_empty() and page().size()==later.size(),"a page replaced half-way leaves one full list (%d / %d)" % [page().size(),later.size()])
	world.hud.close_enhancement() if world.hud.has_method("close_enhancement") else window.close()
	window.open(world.hud.original_main_ui_controller._coordinates,scroll,rows(scroll))
	await process_frame
	window.close()
	await frames(6)
	ck(not window.is_open(),"closing half-way builds nothing more")

func run() -> void:
	root.size=Vector2i(2000,897)
	facts()
	if PRESENCE.definitions() and not OS.get_environment("TWILIGHT_SOURCE_UI").is_empty():
		world=load("res://Main.tscn").instantiate()
		root.add_child(world)
		current_scene=world
		world.save_timer=-1e9
		if ck(QA.enter_game(world),"actual Main started"):
			await QA.wait_for_aden_source(self,world)
			world.set_process(false)
			world.player.set_physics_process(false)
			await original()
		world.queue_free()
		await process_frame
	print("ENCHANT_WINDOW_LINES_RESULT ",JSON.stringify(PRESENCE.partial({"checks":checks,"failures":failures},pack_ran,"original enchant window on actual Main")))
	quit(0 if failures.is_empty() else 1)
