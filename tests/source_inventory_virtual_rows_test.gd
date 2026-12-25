extends SceneTree
## The original inventory (source_main_inventory_view) builds only the
## Inventory_Slot_Set rows near the view: every owned row keeps its scroll
## place, scrolling builds the rows that come in and frees the far ones,
## and a count/marker/selection change over the same rows patches the built
## slots in place (no new scene, no icon re-applied, scroll kept). A changed
## row order, item or number of items builds only the lines it touches, and the
## window then shows exactly what a full rebuild shows. An item whose +N alone
## changed (a 강화 roll) keeps its line: only the badge is written.
## Synthetic geometry always; with TWILIGHT_SOURCE_UI_PACK=<pack root holding
## source523_addons.json> the real original CSB rows are staged and counted.
##   godot --headless --path <repo> --script res://tests/source_inventory_virtual_rows_test.gd
const VIEW=preload("res://scripts/ui/original_ui/source_main_inventory_view.gd")
const PRESENCE = preload("res://tests/pack_presence.gd")
const SLOTS=preload("res://scripts/ui/original_ui/source_main_inventory_slots.gd")
const CHROME=preload("res://scripts/ui/original_ui/source_main_inventory_bindings.gd")
const PACK=preload("res://scripts/ui/original_ui/source_pack.gd")
const PACK_INPUT=preload("res://tests/pack_profile.gd")
var checks: int=0
var failures: Array[String]=[]
var samples: Dictionary={}

class FakePointer extends RefCounted:
	var pointer: int=-2

class FakeBag extends Control:
	var offered: Array[Dictionary]=[]
	var legacy_rows: Array=[]
	var sorted_references: Array[String]=[]
	var inventory_grid_dirty: bool=false
	var inventory_list_rebuilds: int=0
	var native_quantity_revision: int=0
	var native_quantity_reference: String=""
	var entry_reads: int=0
	var category_filter: String="전체"
	var inventory: Dictionary={}
	var capacity_label: Label
	var selected_item: String=""
	var detail_active: bool=false
	var search_line: LineEdit
	var item_grid: GridContainer
	var character_state: Dictionary={"gold":9,"current_weight":3,"max_weight":100,"carrying_capacity":100,"equipped_items":{},"equipped_ammo":"","item_locks":{},"item_instances":{},"enhancement_levels":{}}
	func hide_inventory() -> void:pass
	func _set_category(value: String) -> void:category_filter=value
	func _format_number(value: int) -> String:return str(value)
	func prepare_source_inventory_model() -> void:pass
	func _inventory_entries() -> Array[Dictionary]:
		entry_reads+=1
		return offered.duplicate(true)
	func _bag_display_amount(reference: String) -> int:return int(inventory.get(reference,0))
	func _select_item(reference: String) -> void:selected_item=reference
	func _activate_selected() -> void:pass
	func _is_item_equipped(reference: String) -> bool:return character_state.equipped_items.values().has(reference)
	func _enhance_level(reference: String) -> int:return int(character_state.item_instances.get(reference.get_slice("@@@",1),{}).get("level",0))

## Counts the whole scene records read out of the pack.
class CountingPack extends "res://scripts/ui/original_ui/source_pack.gd":
	var scene_reads: int=0
	func scene(member: String) -> Dictionary:
		scene_reads+=1
		return super.scene(member)

class FakeHud extends Node:
	var lineage_inventory_ui: Control
	var pointer_transfer: RefCounted=FakePointer.new()

class Geometry extends "res://scripts/ui/original_ui/source_main_inventory_view.gd":
	var height: float=300.0
	func _view_height() -> float:return height

class GeometryBuildProbe extends Geometry:
	func _build_line(line: int, _model: Dictionary, _reuse: Dictionary) -> Dictionary:
		_line_scenes[line]=null
		return {"ok":true}

func check(ok: bool, label: String) -> void:
	checks+=1
	if not ok:
		failures.append(label)
		printerr("SOURCE_INVENTORY_VIRTUAL_ROWS_FAIL: "+label)

func _initialize() -> void:_run.call_deferred()

func _run() -> void:
	_geometry()
	_worn_marks()
	_cold_open_ranges()
	var root_path: String=OS.get_environment("TWILIGHT_SOURCE_UI_PACK")
	# Pack launch: the installed original UI the autoload selected, with its pin.
	var ui_dir: String=""
	var ui_sha: String=""
	if root_path.is_empty():
		ui_dir=PACK_INPUT.ui("")
		ui_sha=PACK_INPUT.ui_sha256()
	samples["real_pack"]=not root_path.is_empty() or not ui_dir.is_empty()
	if not root_path.is_empty():await _real(root_path)
	elif not ui_dir.is_empty():await _real_ui(ui_dir,ui_sha)
	print("SOURCE_INVENTORY_VIRTUAL_ROWS_RESULT ",JSON.stringify(PRESENCE.partial({"checks":checks,"failures":failures,"samples":samples}, samples.real_pack, "real original inventory rows", "TWILIGHT_SOURCE_UI_PACK")))
	quit(0 if failures.is_empty() else 1)

func _geometry() -> void:
	var view:=Geometry.new()
	for line: int in range(100):view._lines.append({})
	view._scroll_content=Node2D.new()
	root.add_child(view._scroll_content)
	view._row_y=-260.0
	view._scroll_content.position.y=0.0
	var top: Vector2i=view.line_range(0)
	# Line L is at -260+76L; visible while -300 <= y <= 0 -> L in [1, 3].
	check(top==Vector2i(1,3),"lines in view at the top (%s)" % str(top))
	check(view.line_range(2)==Vector2i(1,5),"build margin around the view")
	view._scroll_content.position.y=-76.0*50.0
	var middle: Vector2i=view.line_range(0)
	check(middle==Vector2i(50,53),"lines in view after scrolling 50 lines (%s)" % str(middle))
	view.height=0.0
	check(view.line_range(0)==Vector2i(1,100),"without the view height every line counts")
	view._lines.clear()
	check(view.line_range(2)==Vector2i(1,0),"no extra lines, no range")
	view._scroll_content.free()

func _cold_open_ranges() -> void:
	var view:=GeometryBuildProbe.new()
	var shell:=Node2D.new()
	view._inventory_scene=shell
	view._scroll_content=Node2D.new()
	shell.add_child(view._scroll_content)
	view._row_y=-260.0
	for line: int in range(100):view._lines.append({})
	var model: Dictionary={"ok":true}
	check(view._sync_lines(model,{},VIEW.COLD_OPEN_BUILD_LINES).ok and view._line_scenes.keys()==[1,2,3,4],
		"cold build retains a partial-edge margin and skips the second offscreen line")
	view._scroll_content.position.y=-76.0
	check(view._sync_lines(model).ok and view._line_scenes.has(5) and view._line_scenes.has(6),
		"scroll restores its full ahead-of-view margin without waiting a frame")
	shell.free()

func _fixture(pack: RefCounted, count: int) -> Dictionary:
	var host:=Node2D.new()
	root.add_child(host)
	var bag:=FakeBag.new()
	bag.capacity_label=Label.new()
	bag.capacity_label.text="%d / 400" % count
	bag.add_child(bag.capacity_label)
	bag.search_line=LineEdit.new()
	bag.add_child(bag.search_line)
	bag.item_grid=GridContainer.new()
	bag.item_grid.columns=4
	bag.add_child(bag.item_grid)
	for index: int in range(count):
		var reference: String="item-%d" % index
		bag.offered.append({"name":"item-%d" % index,"reference":reference,"amount":index+1})
		bag.sorted_references.append(reference)
		bag.inventory[reference]=index+1
	var hud:=FakeHud.new()
	hud.lineage_inventory_ui=bag
	hud.add_child(bag)
	host.add_child(hud)
	var view=VIEW.new()
	# No picture provider result: each slot keeps its original frame with the
	# picture left empty (the view's own no-picture path).
	var configured: Dictionary=view.configure(pack,hud,func(_entry: Dictionary,_context: Dictionary) -> Dictionary:return {"ok":false,"code":"test_no_picture"})
	return {"host":host,"bag":bag,"hud":hud,"view":view,"configured":configured}

## Everything the open bag draws, in drawing order, and what a touch hits.
func _picture(node: Node, out: Array) -> void:
	if node is CanvasItem:
		if not node.visible or node.is_queued_for_deletion():return
		var row: Array=[node.get_class(),node.get_global_transform_with_canvas(),node.modulate,node.self_modulate,node.z_index]
		if node is Sprite2D:row.append_array([node.texture,node.offset,node.region_rect,node.flip_h,node.flip_v])
		if node is Label:row.append_array([node.text,node.size])
		if node.get_class()!="Node2D" or node.get_child_count()==0:out.append(row)
	for child: Node in node.get_children():_picture(child,out)

func _shown(view: RefCounted) -> Dictionary:
	var drawn: Array=[]
	_picture(view._scene,drawn)
	var hits: Dictionary={}
	for reference: String in view._hits:
		var hit: Dictionary=view._hits[reference]
		var control: Control=hit.control
		hits[reference]=[control.get_global_transform_with_canvas(),control.size,control.is_visible_in_tree(),hit.owned_row,hit.shown_selected]
	return {"drawn":drawn,"hits":hits,"scroll":view._scroll_content.position.y,"range":[view._scroll_top,view._scroll_bottom],"lines":view._lines.duplicate(true),"first":view._authored_assignments.duplicate()}

## One change of the owner: the patched window against a full rebuild of it.
func _same_as_rebuilt(view: RefCounted, label: String) -> void:
	var stages: int=int(view.stats.stages)
	var builds: int=int(view.stats.line_builds)
	var scene: Node2D=view._scene
	var reads: int=view._pack.scene_reads
	var result: Dictionary=view.refresh_rows()
	check(result.get("rows_only",false) and int(view.stats.stages)==stages and view._scene==scene,label+": the window is kept")
	check(view._pack.scene_reads==reads,label+": no scene record is read from the pack again (%d)" % (view._pack.scene_reads-reads))
	samples["lines "+label]=int(view.stats.line_builds)-builds
	var patched: Dictionary=_shown(view)
	check(view.refresh().get("handled",false) and int(view.stats.stages)==stages+1,label+": reference rebuild")
	var full: Dictionary=_shown(view)
	# The rebuild builds only near the view; lines kept beyond it are not drawn differently.
	for reference: String in patched.hits.keys():
		if not full.hits.has(reference):patched.hits.erase(reference)
	check(patched.hits==full.hits,label+": the same items at the same places")
	for key: String in ["scroll","range","lines","first"]:check(patched[key]==full[key],label+": same "+key)
	check(full.drawn.size()>50 and full.drawn.all(func(row: Array) -> bool:return patched.drawn.has(row)),label+": everything a rebuild draws is drawn (%d)" % full.drawn.size())
	var order: Array=patched.drawn.filter(func(row: Array) -> bool:return full.drawn.has(row))
	check(order==full.drawn,label+": in the same order")

static func _locked(record: Dictionary) -> Dictionary:
	record.make_read_only()
	return record

## The owner replaces the changed entry, as a roll does; `change` edits the copy.
func _entry_change(bag: FakeBag, change: Callable) -> void:
	var items: Dictionary=bag.character_state.item_instances.duplicate()
	items["u1"]=(items.u1 as Dictionary).duplicate()
	change.call(items.u1)
	bag.character_state.item_instances=items

func _enhanced(bag: FakeBag, view: RefCounted, at: int, place: String) -> void:
	var reference: String="검@@@u1"
	bag.character_state.item_instances={"u1":{"name":"검","level":0,"record":_locked({"name":"검","rows":[1]})}}
	bag.offered.append({"name":"검","reference":reference,"amount":1})
	bag.sorted_references.insert(at,reference)
	_same_as_rebuilt(view,place+" a sword")
	for level: int in [1,4,0]:
		_entry_change(bag,func(entry: Dictionary) -> void:entry.level=level)
		_same_as_rebuilt(view,"%s +%d" % [place,level])
		check(samples["lines %s +%d" % [place,level]]==0,"%s +%d: the line is kept" % [place,level])
		var badge: Node=view._hits[reference].native_slot_scene.source_nodes[SLOTS.AMOUNT]
		check("+%d" % level in str(badge.get_meta("source_text").source_lines) if level>0 else not "+" in str(badge.get_meta("source_text").source_lines),"%s +%d is on the badge: %s" % [place,level,badge.get_meta("source_text").source_lines])
	# What the slot draws besides count and +N still builds its line, and only that one.
	var replaced: Array=[
		["blessing",1,func(entry: Dictionary) -> void:entry["bless_state"]="blessed"],
		["another record",1,func(entry: Dictionary) -> void:entry.record=_locked({"name":"검","rows":[2]})],
		["an equal record",0,func(entry: Dictionary) -> void:entry.record=_locked({"name":"검","rows":[2]})],
		["an unlocked record",0,func(entry: Dictionary) -> void:entry.record={"name":"검","rows":[2]}],
		["an edit in place",1,func(entry: Dictionary) -> void:entry.record.rows[0]=3]]
	for row: Array in replaced:
		_entry_change(bag,row[2])
		_same_as_rebuilt(view,place+" "+str(row[0]))
		check(samples["lines %s %s" % [place,row[0]]]==row[1],"%s %s: %d line(s) built (%d)" % [place,row[0],row[1],samples["lines %s %s" % [place,row[0]]]])
	bag.sorted_references.erase(reference)
	bag.offered.pop_back()
	bag.character_state.item_instances={}
	view.refresh()

## The worn marks: read from the records each time, so an edit in place counts.
func _worn_marks() -> void:
	var worn: Dictionary={"weapon":{"instance_id":"1","name":"검","record":{"name":"검"}},"ring1":{}}
	var before: int=hash(VIEW.worn_marks(worn))
	check(hash(VIEW.worn_marks(worn.duplicate(true)))==before,"equal worn items have equal marks")
	worn.weapon.instance_id="2"
	check(hash(VIEW.worn_marks(worn))!=before,"another physical item changes them")
	worn.weapon.instance_id="1"
	worn.weapon.name="활"
	check(hash(VIEW.worn_marks(worn))!=before,"another name changes them")
	worn.weapon.name="검"
	worn.ring1=worn.weapon
	check(hash(VIEW.worn_marks(worn))!=before,"another worn slot changes them")

func _changed_lines(f: Dictionary, view: RefCounted) -> void:
	var bag: FakeBag=f.bag
	for place: String in ["top","middle"]:
		view._scroll_content.position.y=view._scroll_top if place=="top" else view._scroll_top-76.0*30.0
		check(view._sync_scrolled_lines().get("ok",false) and view.refresh().get("handled",false),place+": rows in view")
		var mid: int=view.line_range(0).x*4+2
		var add: Callable=func(at: int,name: String) -> void:
			bag.offered.append({"name":name,"reference":name,"amount":7});bag.inventory[name]=7
			bag.sorted_references.insert(at,name)
		var drop: Callable=func(at: int) -> void:
			var name: String=bag.sorted_references.pop_at(at)
			for index: int in bag.offered.size():
				if bag.offered[index].reference==name:bag.offered.remove_at(index);break
		add.call(bag.sorted_references.size(),place+" last")
		_same_as_rebuilt(view,place+" item joins the end")
		add.call(0,place+" first")
		_same_as_rebuilt(view,place+" item joins the front")
		add.call(mid,place+" middle")
		_same_as_rebuilt(view,place+" item joins in view")
		for entry: Dictionary in bag.offered:
			if entry.reference==bag.sorted_references[mid]:entry["enhance"]=3
		_same_as_rebuilt(view,place+" one item in view changes")
		for entry: Dictionary in bag.offered:
			if entry.reference==bag.sorted_references[1]:entry["enhance"]=int(entry.get("enhance",0))+1
		_same_as_rebuilt(view,place+" one item of the first line changes")
		# Twice without a rebuild between: the first line is replaced again.
		var stages: int=int(view.stats.stages)
		for turn: int in 2:
			for entry: Dictionary in bag.offered:
				if entry.reference==bag.sorted_references[2]:entry["enhance"]=int(entry.get("enhance",0))+1
			check(view.refresh_rows().get("rows_only",false) and view._line_scenes.has(0) and int(view.stats.stages)==stages,place+" first line replaced, turn %d" % turn)
		bag.selected_item=bag.sorted_references[2]
		_same_as_rebuilt(view,place+" selection after it")
		drop.call(mid)
		_same_as_rebuilt(view,place+" item in view leaves")
		drop.call(0)
		_same_as_rebuilt(view,place+" first item leaves")
		drop.call(bag.sorted_references.size()-1)
		_same_as_rebuilt(view,place+" last item leaves")
		var moved: String=bag.sorted_references.pop_back()
		bag.sorted_references.insert(0,moved)
		_same_as_rebuilt(view,place+" the order changes")
		_enhanced(bag,view,0,place+" front")
		_enhanced(bag,view,mid,place+" in view")
	# Nothing left: the bag is built as before.
	var kept: Array=[bag.offered.duplicate(),bag.sorted_references.duplicate()]
	bag.offered.clear();bag.sorted_references.clear()
	view.refresh_rows()
	check(view.is_open() and view._hits.is_empty(),"an emptied bag shows no item")
	bag.offered.assign(kept[0]);bag.sorted_references.assign(kept[1])
	view.refresh_rows()
	check(view._hits.has(bag.sorted_references[0]),"and its items again")
	# A replaced first line survives closing and opening the bag.
	for entry: Dictionary in bag.offered:
		if entry.reference==bag.sorted_references[1]:entry["enhance"]=9
	view.refresh_rows()
	check(view._line_scenes.has(0),"first line replaced before closing")
	view.close()
	check(view.open(f.host).get("reused_scene",false),"the parked bag opens again")
	# The opening clip and the lines mounted one per frame finish first.
	for frame: int in 60:await process_frame
	var reopened: Dictionary=_shown(view)
	view.refresh()
	var rebuilt: Dictionary=_shown(view)
	check(rebuilt.first==reopened.first and rebuilt.drawn.all(func(row: Array) -> bool:return reopened.drawn.has(row)) and reopened.drawn.filter(func(row: Array) -> bool:return rebuilt.drawn.has(row))==rebuilt.drawn,"and shows the same items")

func _nodes(node: Node) -> int:
	var total: int=1
	for child: Node in node.get_children():total+=_nodes(child)
	return total

func _real(root_path: String) -> void:
	var addons: Variant=JSON.parse_string(FileAccess.get_file_as_string(root_path.path_join("source523_addons.json")))
	await _real_ui(root_path.path_join("ui"),str(addons.ui.manifest_sha256))

func _real_ui(ui_dir: String, manifest_sha256: String) -> void:
	PACK.bake_enabled=false
	var pack=CountingPack.new()
	var opened: Dictionary=pack.open(ui_dir,manifest_sha256)
	check(opened.get("ok",false),"the real UI pack opens")
	if not opened.get("ok",false):return
	var f: Dictionary=_fixture(pack,400)
	check(f.configured.get("ok",false),"the view configures on the real pack (%s)" % str(f.configured.get("code","")))
	if not f.configured.get("ok",false):return
	var view=f.view
	var started: int=Time.get_ticks_usec()
	var opened_view: Dictionary=view.open(f.host)
	var open_ms: float=float(Time.get_ticks_usec()-started)/1000.0
	check(opened_view.get("handled",false),"the original bag opens (%s)" % str(opened_view.get("code","")))
	if not opened_view.get("handled",false):return
	# Cold opening budgets source rows across process frames. Check the
	# actual opened window after that asynchronous budget has settled.
	for frame: int in 16:
		if view._opening_line_tree==null:break
		await process_frame
	check(view._opening_line_tree==null and view.is_open(),"staged source rows finish while the bag is open")
	var built: int=view._line_scenes.size()
	var lines: int=view._lines.size()
	check(lines==99 and built>0 and built<=12,"only rows near the view are built (%d of %d)" % [built,lines])
	check(view._hits.size()==(built+1)*4,"hits cover the built rows only")
	samples["open_ms"]=open_ms
	samples["lines"]=lines+1
	samples["built_lines"]=built+1
	samples["scene_nodes"]=_nodes(view._scene)
	# Scroll to the middle and the end.
	var content: Node2D=view._scroll_content
	var drag:=InputEventScreenDrag.new()
	drag.relative=Vector2(0.0,-76.0*40.0)
	var scale_y: float=absf(content.get_global_transform_with_canvas().get_scale().y)
	drag.relative.y*=scale_y if scale_y>0.0 else 1.0
	started=Time.get_ticks_usec()
	view._forward_scroll_input(drag)
	samples["scroll_40_ms"]=float(Time.get_ticks_usec()-started)/1000.0
	var range_now: Vector2i=view.line_range(0)
	check(range_now.x>30 and view._line_scenes.has(range_now.x) and not view._line_scenes.has(1),"scrolling builds the rows in view and frees the far ones (%s)" % str(range_now))
	check(view._hits.has("item-%d" % (range_now.x*4)),"a scrolled-in slot is hittable")
	var slot_scene: Node2D=view._hits["item-%d" % (range_now.x*4)].native_slot_scene
	var line_scene: Node2D=view._line_scenes[range_now.x]
	var expected_y: float=(view._inventory_scene.get("source_nodes").get(view._line_slot_set) as Node2D).position.y+VIEW.ROW_PITCH*float(range_now.x)
	check(is_equal_approx(line_scene.position.y,expected_y),"a virtual row keeps its own place")
	drag.relative.y=-1e6
	view._forward_scroll_input(drag)
	check(view._line_scenes.has(99) and view._hits.has("item-399"),"the last row is reachable")
	# Back near the middle for the patch checks.
	drag.relative.y=76.0*55.0*(scale_y if scale_y>0.0 else 1.0)
	view._forward_scroll_input(drag)
	var scroll_before: float=view._scroll_content.position.y
	var scene_before: Node2D=view._scene
	var mid: Vector2i=view.line_range(0)
	var target: String="item-%d" % (mid.x*4+1)
	check(view._hits.has(target),"target slot built")
	var target_slot: Node2D=view._hits[target].native_slot_scene
	var stages: int=int(view.stats.stages)
	var builds: int=int(view.stats.line_builds)
	# One arrow: 100 -> 99.
	for entry: Dictionary in f.bag.offered:
		if entry.reference==target:entry.amount=int(entry.amount)-1
	f.bag.inventory_list_rebuilds+=1
	started=Time.get_ticks_usec()
	var patched: Dictionary=view.refresh_rows()
	samples["rows_only_ms"]=float(Time.get_ticks_usec()-started)/1000.0
	check(patched.get("rows_only",false) and int(patched.slots_patched)==1,"a count change patches one slot (%s)" % str(patched.get("slots_patched",patched.get("code",""))))
	check(view._scene==scene_before and view._hits[target].native_slot_scene==target_slot and view._scroll_content.position.y==scroll_before,"scene, slot and scroll kept")
	check(int(view.stats.stages)==stages and int(view.stats.line_builds)==builds,"no stage and no row built")
	for entry: Dictionary in f.bag.offered:
		if entry.reference==target:
			entry.amount=int(entry.amount)-1
			f.bag.inventory[target]=entry.amount
	f.bag.native_quantity_reference=target
	f.bag.native_quantity_revision+=1
	var reads: int=f.bag.entry_reads
	started=Time.get_ticks_usec()
	patched=view.refresh_rows()
	samples["counted_debit_ms"]=float(Time.get_ticks_usec()-started)/1000.0
	check(patched.get("rows_only",false) and int(patched.slots_patched)==1 and f.bag.entry_reads==reads,
		"one certified debit patches the native slot without a full owner read")
	check(view._hits[target].owned_row.amount==f.bag.inventory[target] and view._scene==scene_before \
		and view._hits[target].native_slot_scene==target_slot and view._scroll_content.position.y==scroll_before,
		"the native count uses the same original slot, scroll and scene")
	f.bag.native_quantity_revision+=2
	patched=view.refresh_rows()
	check(patched.get("rows_only",false) and f.bag.entry_reads>reads,"missed revisions ask the full live owner for rows")
	f.bag.character_state.item_locks[target]=true
	patched=view.refresh_rows()
	check(patched.get("rows_only",false) and int(patched.slots_patched)==view._hits.size(),"a lock change patches the built slots' markers")
	# Compare with the full rebuild of the same change.
	started=Time.get_ticks_usec()
	var full: Dictionary=view.refresh()
	samples["full_refresh_ms"]=float(Time.get_ticks_usec()-started)/1000.0
	check(full.get("handled",false) and is_equal_approx(view._scroll_content.position.y,scroll_before),"a full refresh keeps the scroll")
	await _changed_lines(f,view)
	# Reopen must use the retained authored shell, never a fake or legacy row.
	var open_identity: Node2D=view._scene
	view.close()
	check(not view.is_open() and not open_identity.visible,"original closed shell is hidden")
	started=Time.get_ticks_usec()
	var reopened: Dictionary=view.open(f.host)
	samples["reopen_ms"]=float(Time.get_ticks_usec()-started)/1000.0
	check(reopened.get("reused_scene",false) and view._scene==open_identity,"reopen replays the original native shell")
	check(is_equal_approx(view._scroll_content.position.y,view._scroll_top),"reopen resets original scroll to its authored top")
	samples["stats"]=view.stats.duplicate()
	view.close(false)
	f.host.free()
