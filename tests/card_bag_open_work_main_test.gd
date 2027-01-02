extends SceneTree
## Opening a card list (변신, 마법인형, 성물) or the bag again decodes no pack
## scene record: what a binder asked the whole records for is kept as numbers
## (source_layout_facts, the chrome's chosen nodes). The tap builds only the
## card rows in view, a grade row only the state it shows, and the screen is
## the same as one built with nothing kept and every grade row complete.
## Needs the private original pack (--source523-pack). Nothing is saved.
const QA=preload("res://tests/qa_class_selection.gd")
const PRESENCE=preload("res://tests/pack_presence.gd")
const Facts=preload("res://scripts/ui/original_ui/source_layout_facts.gd")
const Scene=preload("res://scripts/ui/original_ui/sprite_scene.gd")
const CardWindow=preload("res://scripts/ui/original_ui/source_main_change_window.gd")
var checks: int=0
var failures: Array[String]=[]
var world: Node
var controller: Object
var records: Records

## The pack's record file, counting the scene records read from it.
class Records extends RefCounted:
	var file: RefCounted
	var scenes: Array[String]=[]
	func has(id: String) -> bool:return file.has(id)
	func read(id: String) -> Variant:
		if id.begins_with("s:"):scenes.append(id.trim_prefix("s:"))
		return file.read(id)

## The first thing two screens draw differently, for the failure line.
static func difference(a: Array, b: Array) -> String:
	for i: int in range(maxi(a.size(),b.size())):
		if i>=a.size() or i>=b.size() or a[i]!=b[i]:return "%d of %d/%d: %s / %s" % [i,a.size(),b.size(),str(a[i]) if i<a.size() else "-",str(b[i]) if i<b.size() else "-"]
	return ""

func check(ok: bool, label: String) -> void:
	checks+=1
	if not ok:
		failures.append(label)
		printerr("CARD_BAG_OPEN_WORK_FAIL: ",label)

func _initialize() -> void: call_deferred("run")

func frames(count: int) -> void:
	for i: int in range(count):await process_frame

func forget() -> void:
	Facts._members.clear()
	Scene._scoped_trees.clear()
	controller._inventory_view._chrome.set("_layout_pack",[])

## Everything `node` draws, in its drawing order; particles fly at random.
static func drawn(node: Node, out: Array=[]) -> Array:
	var script: Script=node.get_script()
	if script!=null and script.resource_path.ends_with("source_particle.gd"):return out
	if node is CanvasItem:
		if not node.visible:return out
		var own: Array=[node.get_class(),str(node.name) if not str(node.name).begins_with("@") else "",node.get_global_transform_with_canvas(),node.z_index,node.modulate,node.self_modulate]
		if node is Control:own.append_array([node.size,node.mouse_filter])
		for field: String in ["texture","region_rect","flip_h","source_lines"]:
			var value: Variant=node.get(field)
			own.append([value.get_size(),value.get_instance_id()] if value is Texture2D else value)
		var material: ShaderMaterial=node.material as ShaderMaterial
		if material!=null:
			for name: String in ["source_pma","source_gray","source_display_color"]:own.append(material.get_shader_parameter(name))
		out.append(own)
	for child: Node in node.get_children():drawn(child,out)
	return out

func open_cards(category: String) -> Dictionary:
	records.scenes.clear()
	world.hud.open_catalog(category)
	var window: RefCounted=controller._change_window
	var result: Dictionary={"reads":records.scenes.duplicate(),"tap_cards":window._card_scenes.size(),"tap_range":window._card_range}
	await frames(2)
	result.merge({"cards":window._card_scenes.size(),"range":window._card_range,"drawn":drawn(window._scene)})
	return result

func close_cards() -> void:
	controller.close_change_window()
	world.hud._close_workspace()
	await frames(2)

func cards(category: String) -> void:
	forget()
	var first: Dictionary=await open_cards(category)
	var window: RefCounted=controller._change_window
	check(window.is_open() and window._cards.size()>12,category+" lists its deck")
	check(first.tap_range==Vector2i(0,9) and first.tap_cards==9,category+": the tap builds the three rows in view: "+str(first.tap_range))
	check(first.range==Vector2i(0,12) and first.cards==12,category+": the next frame builds the row beyond them: "+str(first.range))
	var twice: Array=first.reads.filter(func(member: String) -> bool:return first.reads.count(member)>1)
	check(twice.is_empty(),category+": no record is decoded twice in one open: "+str(twice))
	await grade_rows(window,category)
	await close_cards()
	var again: Dictionary=await open_cards(category)
	check(again.reads.is_empty(),category+": opened again, no record is decoded: "+str(again.reads))
	check(again.drawn==first.drawn and not first.drawn.is_empty(),category+": and the screen is the same: "+difference(first.drawn,again.drawn))
	# Half a row further: rows 0 to 3 have a pixel in view.
	window._scroll=-75.0
	window.refresh()
	check(window._card_range==Vector2i(0,12),category+": a scrolled list builds every row with a pixel in view: "+str(window._card_range))
	window._scroll=-151.0
	window.refresh()
	check(window._card_range==Vector2i(3,12),category+": and not the one above it: "+str(window._card_range))
	await close_cards()
	window._scroll=0.0

## Each grade row draws what the complete row (both states, all pictures) draws.
func grade_rows(window: RefCounted, category: String) -> void:
	var host:=Node2D.new()
	root.add_child(host)
	var pack: RefCounted=controller._pack
	for grade: String in CardWindow.SIDEBAR:
		for on: bool in [false,true]:
			var built: Dictionary=window._grade_row(grade,"( 1 / 2 )",on)
			check(built.get("ok",false),category+" grade row builds: "+str(built))
			if not built.get("ok",false):continue
			var scope: Array[int]=Facts.subtree(pack,CardWindow.GRADE_ROW,[CardWindow.ROW_PANEL])
			var whole:=Scene.new()
			var bindings: Dictionary=built.scene._bindings.duplicate()
			check(whole.configure_nodes(pack,CardWindow.GRADE_ROW,scope,bindings).get("ok",false),"the complete row builds")
			check(built.scene.source_nodes.size()<whole.source_nodes.size(),"%s: the row leaves out what it hides (%d of %d)" % [grade,built.scene.source_nodes.size(),whole.source_nodes.size()])
			host.add_child(built.scene)
			host.add_child(whole)
			check(drawn(built.scene)==drawn(whole),"%s %s: the row draws the complete row" % [grade,str(on)])
			built.scene.free()
			whole.free()
	host.free()

func bag() -> void:
	var view: RefCounted=controller._inventory_view
	var shown: Array=[]
	for visit: int in 2:
		view.invalidate_cache()
		await frames(2)
		if visit==0:
			forget()
			# The icons' slot contract is the controller's, read once a session.
			controller._icon_slot_contract("UI/CommonUi/Common_Slot.csb",15012)
		records.scenes.clear()
		world.hud.toggle_inventory()
		var read: Array=records.scenes.duplicate()
		check(view.is_open(),"the original bag opens")
		if visit==0:
			var twice: Array=read.filter(func(member: String) -> bool:return read.count(member)>1)
			check(twice.is_empty(),"bag: no record is decoded twice in one open: "+str(twice))
		else:check(read.is_empty(),"bag: built again, no record is decoded: "+str(read))
		check(view._view_height()>0.0,"bag: the list knows its height")
		await frames(40)
		shown.append(drawn(view._scene))
		world.hud.toggle_inventory()
		await frames(2)
	check(shown[0]==shown[1] and not shown[0].is_empty(),"bag: and the screen is the same: "+difference(shown[0],shown[1]))

## After a minute without a window its projected scenes are given back
## (source_idle_release); the kept numbers hold none of them. The next open
## decodes each record once more, for the renderer only.
func after_release(category: String) -> void:
	var first: Dictionary=await open_cards(category)
	await close_cards()
	while Scene.release_scoped_tree():pass
	check(Scene._scoped_trees.is_empty() and not Facts._members.is_empty(),"the scenes are given back, the numbers stay")
	var again: Dictionary=await open_cards(category)
	var twice: Array=again.reads.filter(func(member: String) -> bool:return again.reads.count(member)>1)
	check(not again.reads.is_empty() and twice.is_empty(),category+": opened after that, each record is decoded once: "+str(again.reads))
	check(again.drawn==first.drawn,category+": and the screen is the same: "+difference(first.drawn,again.drawn))
	await close_cards()

## A bag of one row asks its list's height only when it gains a second row,
## outside a stage: the decoded window record is not kept for that.
func small_bag() -> void:
	var view: RefCounted=controller._inventory_view
	view.invalidate_cache()
	world.inventory.clear()
	world.item_instances.clear()
	var ids: Array=world.catalog_item_by_source_id.keys()
	ids.sort()
	for i: int in 2:world._grant_playtest_catalog_variant(str(ids[i*7]),1)
	world._update_hud()
	await frames(5)
	forget()
	view._scroll_view_height=-1.0
	world.hud.toggle_inventory()
	await frames(10)
	var stages: int=int(view.stats.stages)
	check(view.is_open() and view._lines.is_empty() and view._scroll_view_height<0.0,"small bag: one row, its height not asked: %d lines" % view._lines.size())
	for i: int in range(2,16):world._grant_playtest_catalog_variant(str(ids[i*7]),1)
	world._update_hud()
	await frames(20)
	check(int(view.stats.stages)==stages and not view._lines.is_empty() and view._scroll_view_height>0.0,"small bag: more rows come without a stage: %d lines" % view._lines.size())
	check(not view._stage_reads,"small bag: no decoded record is kept")
	world.hud.toggle_inventory()
	view.invalidate_cache()
	check(not view._stage_reads,"small bag: nor after it is closed")

func run() -> void:
	if PRESENCE.absent(self,"CARD_BAG_OPEN_WORK_RESULT","the original card windows and bag on actual Main"):return
	seed(20270101)
	root.size=Vector2i(1280,720)
	world=load("res://Main.tscn").instantiate()
	root.add_child(world)
	check(QA.enter_game(world),"actual Main enters")
	await QA.wait_for_aden_source(self,world)
	world.save_timer=-100000.0
	await frames(120)
	controller=world.hud.original_main_ui_controller
	records=Records.new()
	records.file=controller._pack._records
	controller._pack._records=records
	check(controller._inventory_view!=null,"the original bag view is connected")
	for category: String in ["성물","마법인형","변신"]:await cards(category)
	await after_release("성물")
	await bag()
	await small_bag()
	controller._pack._records=records.file
	world.queue_free()
	await process_frame
	print("CARD_BAG_OPEN_WORK_RESULT ",JSON.stringify({"checks":checks,"failures":failures}))
	quit(0 if failures.is_empty() else 1)
