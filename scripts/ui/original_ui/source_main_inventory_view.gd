extends RefCounted
## Native inventory presentation: the original Inventory_All window with one
## original Inventory_Slot_Set row (4 slots, or 8 extended) per line of the
## current filtered owner model. The first row is the authored instance inside
## ScrollView_Item; every further line is another instance of the same
## original Inventory_Slot_Set.csb placed one slot pitch lower, the way the
## client fills that ScrollView. Dragging scrolls the rows inside its clip.
const Scene=preload("res://scripts/ui/original_ui/sprite_scene.gd")
const FRAME_HITCH=preload("res://scripts/boot/frame_hitch_log.gd")
const Chrome=preload("res://scripts/ui/original_ui/source_main_inventory_bindings.gd")
const Facts=preload("res://scripts/ui/original_ui/source_layout_facts.gd")
const Slots=preload("res://scripts/ui/original_ui/source_main_inventory_slots.gd")
const Search=preload("res://scripts/ui/original_ui/source_main_inventory_search.gd")
const PARENT="UI/FloatingUiScene.csb"
const PROJECT=1572
const SLOT_SET=56036
const SLOT_OFFSETS: Array[int]=[5464,5212,4972,4732]
const EXTENSION_SLOT_OFFSETS: Array[int]=[3900,3660,3420,3180,2940,2700,2460,2212]
var _native_capacity: int=4
signal return_to_current_requested(reason: Dictionary)
signal native_scene_changed(presentation: Dictionary)
signal selection_refreshed
signal closed
signal source_scroll_input(event: InputEvent)
var _pack: RefCounted
var _hud: WeakRef
var _bag: WeakRef
var _parent: WeakRef
var _chrome: RefCounted
var _slots: RefCounted
var _scene: Node2D
var _inventory_scene: Node2D
var _hits: Dictionary={}
var _bounds: Control
var _refreshing: bool=false
# One hidden bounded viewport for somebody reopening the same bag soon.
# It is never input-active, never retained across pack/controller changes,
# and is released by the HUD after this inactivity window. Phone report
# 2026-12-06T093645Z measured a full build at ~1.3MB GPU textures and ~1.1k
# nodes (UI page cache peak 16MB), with 13 full rebuilds in a 19 minute
# session; a parked view is hidden and PROCESS_MODE_DISABLED, so one minute
# of keep-alive costs little and removes most 400ms+ reopen rebuilds.
const REOPEN_WINDOW_MS: int=60000
const REOPEN_HIT_LIMIT: int=80
## Memory a full inventory build adds (user 2026-12-06: measure before
## lengthening REOPEN_WINDOW_MS). GPU texture KB and node count around the
## initial-open stage, plus the UI page cache bytes it pinned. Read by the
## phone performance report (frame_hitch_probe.alive_fields "inv_*").
static var memory_probe: Dictionary={"builds":0,"tex_kb":-1,"tex_kb_max":-1,"nodes":0,"nodes_max":0,"uipage_kb":0,"uipage_kb_max":0}
var _parked_until: int=0
var _resume_process_mode: int=Node.PROCESS_MODE_INHERIT
var _bound_inputs: Array=[]
var _bound_asset_key: Array=[]
var _authored_assignments: Dictionary={}
var _search: RefCounted
const DETAIL_BUTTON=1328
const DETAIL_ICON=1380
const DETAIL_SCOPE: Array[int]=[DETAIL_BUTTON,1788,DETAIL_ICON]
var _detail_scene: Node2D
var _detail_area: Control
var _detail_reference: String=""
var _detail_slot: Node2D
var _detail_supported: bool=false
var search_result: Dictionary={}
## Vertical pitch between original slot rows (the authored horizontal slot
## pitch of Inventory_Slot_Set: -117, -41, 35, 111).
const ROW_PITCH: float=76.0
## Half an original slot, kept below the last row when scrolled to the end.
const ROW_TAIL: float=40.0
var _scroll_content: Node2D
var _scroll_top: float=0.0
var _scroll_bottom: float=0.0
var _scroll_view_height: float=-1.0
## The pack and slot set that height was read for. It is the authored view's
## own size: reading it decodes the whole Inventory_All scene record from the
## pack, once per change of the bag before.
var _scroll_height_key: Array=[]
var _scroll_dragging: bool=false
var _scroll_moved: float=0.0
var _row_scenes: Array[Node2D]=[]
## Virtual rows: line -> {slot offset -> reference} for every line below the
## authored one (line 1 = _lines[0]); only lines near the view are built
## (_line_scenes: line -> row scene).
var _lines: Array[Dictionary]=[]
## The decoded records of the stage being built; null outside one. A whole
## record (Inventory_All is 2 MB) never outlives the call that read it.
var _stage_reads: Variant=null
var _line_scenes: Dictionary={}
## The first line is part of the authored scene. Once one of its items changed
## under an open (or parked) window it is built like the others, as line 0,
## and the authored row stays hidden until the next full stage.
var _first_line_built: bool=false
var _line_slot_set: int=SLOT_SET
var _line_offsets: Array[int]=[]
var _line_variant: String="Nd_Slot"
var _opening_line_tree: SceneTree
var _opening_line_model: Dictionary={}
var _opening_line_inputs: Array=[]
## Lines built beyond each edge of the view, and freed past KEEP_LINES.
const BUILD_LINES: int=2
# One complete extra row still covers partially visible slot art on a cold
# open (row tail 40 < pitch 76). Avoid building the second offscreen row in
# the tap handler; normal scroll continues to build ahead synchronously.
const COLD_OPEN_BUILD_LINES: int=1
const KEEP_LINES: int=4
## What the built slots depend on besides counts/markers/selection (order,
## references, item records, layout); equal keys allow a rows-only refresh.
var _layout: int=0
var _marker_key: int=0
## Work counters: full stages, row scenes built, rows-only refreshes and
## slots patched by them.
var stats: Dictionary={"stages":0,"line_builds":0,"lines_freed":0,"rows_only":0,"slot_patches":0,"reopens":0,"relayouts":0}

func configure(pack: RefCounted, hud: Node, image_owner_provider: Callable=Callable()) -> Dictionary:
	if not is_instance_valid(hud):return _unsupported("source_inventory_view_hud_unavailable")
	var bag: Variant=hud.get("lineage_inventory_ui")
	if not is_instance_valid(bag):return _unsupported("source_inventory_view_existing_bag_required")
	_pack=pack
	_hud=weakref(hud)
	_bag=weakref(bag)
	_chrome=Chrome.new()
	_slots=Slots.new()
	var result: Dictionary=_chrome.configure(pack,hud,Callable(self,"_on_native_closed"),false)
	if not result.get("ok",false):return _unsupported_result(result)
	result=_slots.configure(pack,hud,image_owner_provider)
	if not result.get("ok",false):return _unsupported_result(result)
	# Only use the released Common_Slot detail art and authored control, when
	# the selected pack admits the whole branch. Old partial packs keep long press.
	if bag.has_method("open_item_info"):
		var slot: Dictionary=pack.scene(Slots.SLOT_MEMBER)
		var button: Dictionary=Scene._node_at_offset(slot.get("nodeTree",{}),DETAIL_BUTTON)
		_detail_supported=button.get("classname")=="Button" and not Scene._node_at_offset(button,DETAIL_ICON).is_empty()
	_chrome.model_changed.connect(_on_category_changed)
	_chrome.search_requested.connect(_open_search)
	_chrome.move_mode_changed.connect(_sync_detail_control)
	_chrome.multi_changed.connect(_on_multi_changed)
	_slots.checked_provider=Callable(_chrome,"is_checked")
	_slots.selection_changed.connect(_on_selection_changed)
	if pack.manifest.get("scenes",{}).has(Search.MEMBER):
		var candidate=Search.new()
		search_result=candidate.configure(pack,bag)
		if search_result.get("ok",false):_search=candidate
	return {"ok":true,"handled":false,"configured":true,"native_capacity":4,"supported_native_capacities":[4,8],"parent_contract":Chrome.parent_contract(PARENT),"partial_source_scene":true,"complete_screen_contract":false}

func open(parent: Node) -> Dictionary:
	if not is_instance_valid(parent):return _unsupported("source_inventory_view_existing_canvas_required")
	_parent=weakref(parent)
	var started: int=FRAME_HITCH.now()
	var reused: Dictionary=_try_reopen(parent)
	if reused.get("ok",false):
		FRAME_HITCH.detail("ui.inventory_reopen",started)
		return reused
	if _parked_until!=0: invalidate_cache()
	return _stage(parent,true)

func is_open() -> bool:
	return _parked_until==0 and is_instance_valid(_scene) and not _scene.is_queued_for_deletion() and _scene.is_inside_tree()

func close(keep_warm: bool=true) -> void:
	_stop_opening_lines()
	close_search()
	if _chrome!=null:
		_chrome.close_sort()
		_chrome.cancel_move()
	if not keep_warm: invalidate_cache(); return
	if not is_open():return
	if _hits.size()>REOPEN_HIT_LIMIT or not is_instance_valid(_scroll_content): invalidate_cache(); return
	_parked_until=Time.get_ticks_msec()+REOPEN_WINDOW_MS
	_resume_process_mode=_scene.process_mode
	_scene.hide()
	_scene.process_mode=Node.PROCESS_MODE_DISABLED
	_scroll_dragging=false
	_scroll_moved=0.0
	# Closing this native presentation never clears selection or owns saves.

func expire_cache() -> void:
	if _parked_until!=0 and Time.get_ticks_msec()>=_parked_until:invalidate_cache()

func invalidate_parked_cache() -> void:
	if _parked_until!=0:invalidate_cache()

func invalidate_cache() -> void:
	_stop_opening_lines()
	_stage_reads=null
	var previous: Node2D=_scene
	_parked_until=0
	_scene=null
	_clear_detail_control()
	_inventory_scene=null
	_bounds=null
	_scroll_content=null
	_hits.clear()
	_row_scenes.clear()
	_line_scenes.clear()
	_lines.clear()
	_bound_inputs.clear()
	_bound_asset_key.clear()
	_authored_assignments.clear()
	_first_line_built=false
	_layout_rows={}
	if is_instance_valid(previous) and not previous.is_queued_for_deletion():
		previous.hide()
		previous.queue_free()

func _source_asset_key() -> Array:
	var bag: Object=_bag.get_ref() if _bag!=null else null
	return [str(_pack.get("manifest_sha256")) if _pack!=null else "",str(_pack.get("root")) if _pack!=null else "",bag.get("native_inventory_asset_revision") if bag!=null else null]

# These scalars are supplied by the existing owner. An unknown revision never
# takes the no-snapshot path (e.g. external legacy hosts).
func _owner_inputs() -> Array:
	var bag: Object=_bag.get_ref() if _bag!=null else null
	if bag==null:return []
	var revision: Variant=bag.get("inventory_list_rebuilds")
	if not revision is int or bag.get("inventory_grid_dirty")!=false:return []
	var search: Variant=bag.get("search_line")
	return [revision,bag.get("category_filter"),search.text if search is LineEdit else "",bag.get("selected_item"),_marker_inputs(),bag.get("native_quantity_revision")]

## Per-reference slot keys of the shown layout ({global, rows}).
var _layout_rows: Dictionary={}
## Reopens that rebuilt only the lines whose items changed.
## 523.1335 가방 열기 2.8 s while hunting: a new item kind picked up while the
## bag was closed changed the layout key and rebuilt the whole window. New
## kinds join the end of the acquisition order, so the authored first line
## is usually unchanged: keep it and every unchanged line, free the changed
## lines (rebuilt by _sync_lines as they come into view).
## An open window (`keep_scroll`) takes the same path when an item came, went
## or changed its rank, instead of building every node of the bag again.
func _relayout_lines(model: Dictionary, keys: Dictionary, keep_scroll: bool=false) -> bool:
	if not is_instance_valid(_scroll_content) or not is_instance_valid(_inventory_scene):return false
	if int(model.native_capacity)!=_native_capacity or str(model.authored_variant)!=_line_variant or int(model.slot_project_offset)!=_line_slot_set:return false
	if keys.global!=_layout_rows.get("global"):return false
	var columns: int=_line_offsets.size()
	var assignments: Dictionary={}
	var extra_rows: Array[Dictionary]=[]
	for index: int in range(model.current_display_rows.size()):
		var reference: Variant=model.current_display_rows[index].get("reference")
		if not reference is String or reference.is_empty():return false
		var line: int=index/columns
		if line==0:assignments[_line_offsets[index]]=reference
		else:
			while extra_rows.size()<line:extra_rows.append({})
			extra_rows[line-1][_line_offsets[index%columns]]=reference
	var old_rows: Dictionary=_layout_rows.get("rows",{})
	if assignments!=_authored_assignments or not _same_slots(assignments,old_rows,keys.rows):
		# An emptied (or first filled) bag has no line to replace.
		var authored_row: Variant=_inventory_scene.get("source_nodes").get(_line_slot_set)
		if assignments.is_empty() or _authored_assignments.is_empty() or not authored_row is Node2D:return false
		for reference: Variant in _authored_assignments.values():_hits.erase(reference)
		_drop_line(0)
		authored_row.hide()
		_first_line_built=true
		_authored_assignments=assignments
	# Free the built lines whose slots changed (or that no longer exist).
	for line: Variant in _line_scenes.keys():
		var index: int=int(line)-1
		if index<0:continue
		if index<extra_rows.size() and extra_rows[index]==_lines[index] and _same_slots(extra_rows[index],old_rows,keys.rows):continue
		for reference: Variant in (_lines[index] as Dictionary).values():_hits.erase(reference)
		_drop_line(int(line))
	_lines=extra_rows
	_layout=int(keys.layout)
	_layout_rows=keys
	var scrolled: float=_scroll_content.position.y
	_scroll_content.position.y=_scroll_top
	_bind_scroll(_inventory_scene,_line_slot_set,extra_rows.size())
	if keep_scroll and is_instance_valid(_scroll_content):_scroll_content.position.y=clampf(scrolled,_scroll_bottom,_scroll_top)
	stats.relayouts+=1
	return true

func _drop_line(line: int) -> void:
	var old: Variant=_line_scenes.get(line)
	if old==null:return
	_line_scenes.erase(line)
	_row_scenes.erase(old)
	if is_instance_valid(old):
		old.hide()
		old.queue_free()

## True when every reference of `slots` has the same slot key in both maps.
static func _same_slots(slots: Dictionary, before: Dictionary, after: Dictionary) -> bool:
	for reference: Variant in slots.values():
		if not before.has(reference) or before[reference]!=after.get(reference):return false
	return true

func _try_reopen(parent: Node) -> Dictionary:
	expire_cache()
	if _parked_until==0 or not is_instance_valid(_scene) or _scene.is_queued_for_deletion() or _scene.get_parent()!=parent:return {}
	if _bound_asset_key!=_source_asset_key() or not _slots._identities().get("ok",false):return {}
	var bag: Object=_bag.get_ref() if _bag!=null else null
	if bag==null or bag.get("detail_active")==true:return {}
	var branch: Dictionary=_owner_branch(bag)
	if not branch.get("ok",false) or int(branch.capacity)!=_native_capacity:return {}
	var inputs: Array=_owner_inputs()
	var model: Dictionary={}
	if inputs.is_empty() or inputs!=_bound_inputs:
		model=_eligible_model()
		if not model.get("ok",false):return {}
		var keys: Dictionary=_row_keys(model)
		if int(keys.layout)!=_layout and not _relayout_lines(model,keys):return {}
	if not _scene.play("Inventory_All_On",false).get("ok",false):return {}
	_inventory_scene.seek_frame(70.0 if _native_capacity==8 else 86.0)
	if _first_line_built:_inventory_scene.get("source_nodes").get(_line_slot_set).hide()
	if not _chrome.refresh_existing(_inventory_scene).get("ok",false):return {}
	if not _chrome.bind_presented(_inventory_scene).get("ok",false):return {}
	if not model.is_empty() and _patch_current_rows(model)<0:return {}
	# Match fresh-open scroll behavior; scrolling while closed is impossible.
	_scroll_content.position.y=_scroll_top
	var lines: Dictionary=_sync_lines(model,{},COLD_OPEN_BUILD_LINES,0)
	if not lines.get("ok",false):return {}
	# An armed use label may have expired while the panel was hidden.
	for reference: String in _hits:
		if not _slots.refresh_action(_hits[reference].native_slot_scene,reference).get("ok",false):return {}
	_parked_until=0
	_scene.process_mode=_resume_process_mode
	_scene.show()
	_bound_inputs=_owner_inputs()
	_sync_detail_control()
	stats.reopens+=1
	if lines.get("pending",false):_start_opening_lines(model)
	var shown: Dictionary=_open_result()
	shown["reused_scene"]=true
	native_scene_changed.emit(shown.duplicate(true))
	return shown

func refresh() -> Dictionary:
	if _refreshing:return {"ok":true,"handled":is_open(),"refresh_pending":true}
	if not is_open():return _unsupported("source_inventory_view_not_open")
	var parent: Object=_parent.get_ref() if _parent!=null else null
	if parent==null:return _fallback(_unsupported("source_inventory_view_canvas_unavailable"))
	return _stage(parent,false)

func refresh_chrome() -> Dictionary:
	# The HUD has established that all row/selection/layout inputs are unchanged.
	# Keep live slots, playback, scroll, hit controls and texture owners intact.
	if _refreshing:return {"ok":true,"handled":is_open(),"refresh_pending":true}
	if not is_open():return _unsupported("source_inventory_view_not_open")
	if _chrome==null or _slots==null or not is_instance_valid(_inventory_scene):return refresh()
	if not _slots._identities().get("ok",false):return refresh()
	var started: int=FRAME_HITCH.now()
	var result: Dictionary=_chrome.refresh_existing(_inventory_scene)
	FRAME_HITCH.detail("ui.inventory_chrome",started)
	if not result.get("ok",false):return refresh()
	var shown: Dictionary=presentation()
	shown["ok"]=true
	shown["handled"]=true
	shown["chrome_only"]=true
	return shown

## Counts, lock/equip markers or selection changed while the rows, their
## order, item records and layout did not: patch the built slots' amount
## text and markers in place (no icon is re-applied, the scroll and every
## scene stay). Anything else (or a failed patch) rebuilds via refresh().
## `brief`: for the HUD's own refresh, which reads no scene or control back.
func refresh_rows(brief: bool=false) -> Dictionary:
	if _refreshing:return {"ok":true,"handled":is_open(),"refresh_pending":true}
	if not is_open():return _unsupported("source_inventory_view_not_open")
	if _chrome==null or _slots==null or not is_instance_valid(_inventory_scene) or _layout==0 or _source_asset_key()!=_bound_asset_key:return refresh()
	var started: int=FRAME_HITCH.now()
	var inputs: Array=_owner_inputs()
	var patched: int=_patch_counted_debit(inputs)
	if patched<0:
		var model: Dictionary=_eligible_model()
		if not model.get("ok",false):return refresh()
		var keys: Dictionary=_row_keys(model)
		var shown_hits: Dictionary={}
		var relaid: bool=int(keys.layout)!=_layout
		if relaid:
			_stop_opening_lines()
			shown_hits=_hits.duplicate()
			if not _relayout_lines(model,keys,true):return refresh()
		patched=_patch_current_rows(model)
		if patched<0:return refresh()
		if relaid and not _sync_lines(model,shown_hits,COLD_OPEN_BUILD_LINES).get("ok",false):return refresh()
	var result: Dictionary=_chrome.refresh_existing(_inventory_scene)
	if not result.get("ok",false):return refresh()
	_bound_inputs=_owner_inputs()
	_sync_glints()
	stats.rows_only+=1
	stats.slot_patches+=patched
	FRAME_HITCH.detail("ui.inventory_rows",started)
	var shown: Dictionary={} if brief else presentation()
	shown["ok"]=true
	shown["handled"]=true
	shown["rows_only"]=true
	shown["slots_patched"]=patched
	return shown

## A single retained-row debit preserves the owner's order and receipt. Use
## the existing visible slot proof; future input still resolves live entries.
func _patch_counted_debit(inputs: Array) -> int:
	if inputs.size()!=6 or _bound_inputs.size()!=6 or not inputs[5] is int or not _bound_inputs[5] is int \
			or inputs[5]!=int(_bound_inputs[5])+1 or inputs.slice(0,5)!=_bound_inputs.slice(0,5) \
			or _opening_line_tree!=null:
		return -1
	var bag: Object=_bag.get_ref() if _bag!=null else null
	var reference: String=str(bag.get("native_quantity_reference")) if bag!=null else ""
	if reference.is_empty() or not _slots._identities().get("ok",false):return -1
	var hit: Dictionary=_hits.get(reference,{})
	if hit.is_empty():return 0 # The next visible window will read the current amount.
	var row: Dictionary=hit.owned_row.duplicate()
	var amount: int=bag.call("_bag_display_amount",reference)
	if amount<1 or amount!=int(row.get("amount",0))-1:return -1
	row.amount=amount
	var unique: Dictionary={reference:1}
	var model: Dictionary={"ok":true,"owned_by_reference":{reference:row},"owned_reference_counts":unique,"displayed_reference_counts":unique}
	if not _slots.refresh_slot(hit.native_slot_scene,reference,model).get("ok",false):return -1
	hit.owned_row=row
	hit["shown_badge"]=_slots.badge_text(row)
	return 1

## Shared by a live refresh and a still-hidden eligible reopen. A failed
## patch must not expose any partially refreshed slot.
func _patch_current_rows(model: Dictionary) -> int:
	var markers: int=_marker_inputs()
	var marker_changed: bool=markers!=_marker_key
	var bag: Object=_bag.get_ref() if _bag!=null else null
	var selected: Variant=bag.get("selected_item") if bag!=null else null
	var patched: int=0
	for reference: String in _hits:
		var hit: Dictionary=_hits[reference]
		var current: Variant=model.owned_by_reference.get(reference)
		if not current is Dictionary:return -1
		var was_selected: bool=bool(hit.get("shown_selected",false))
		if not marker_changed and int((hit.owned_row as Dictionary).get("amount",-1))==int(current.get("amount",-2)) and was_selected==(selected==reference) and hit.get("shown_badge")==_slots.badge_text(current):continue
		var patch: Dictionary=_slots.refresh_slot(hit.native_slot_scene,reference,model)
		if not patch.get("ok",false):return -1
		hit["owned_row"]=(current as Dictionary).duplicate(true)
		hit["shown_selected"]=selected==reference
		hit["shown_badge"]=_slots.badge_text(current)
		patched+=1
	_marker_key=markers
	return patched

func select(reference: String) -> Dictionary:
	if not is_open():return _unsupported("source_inventory_view_not_open")
	if move_pending():return _chrome.move_to(reference)
	if multi_pending():return _chrome.toggle_check(reference)
	_tap_model=_shown_rows(reference)
	var selected: Dictionary=_slots.select_reference(reference,_tap_model)
	_tap_model={}
	return selected

## The rows the built slots show, for a tap that only moves the selection.
## Each tap read the whole bag twice (once to check the tapped row, once to
## repaint). {} when the bag changed since the slots were painted or the tapped
## stack no longer holds the shown amount: then the bag is read as before.
var _tap_model: Dictionary={}
func _shown_rows(reference: String) -> Dictionary:
	var inputs: Array=_owner_inputs()
	if inputs.size()!=6 or _bound_inputs.size()!=6 or inputs.slice(0,3)!=_bound_inputs.slice(0,3) or inputs[5]!=_bound_inputs[5] or not _hits.has(reference):return {}
	var bag: Object=_bag.get_ref()
	if not bag.has_method("_bag_display_amount") or bag.call("_bag_display_amount",reference)!=int(_hits[reference].owned_row.get("amount",0)):return {}
	var rows: Dictionary={}
	var once: Dictionary={}
	for shown: String in _hits:
		rows[shown]=_hits[shown].owned_row
		once[shown]=1
	return {"ok":true,"owned_by_reference":rows,"owned_reference_counts":once,"displayed_reference_counts":once}

func move_pending() -> bool:
	return is_open() and _chrome != null and _chrome.move_pending()

func cancel_move() -> void:
	if move_pending():_chrome.cancel_move()
	if multi_pending():_chrome.cancel_multi()

## 일괄 용해 selection mode of the original bottom row (Nd_Sub).
func multi_pending() -> bool:
	return is_open() and _chrome != null and _chrome.multi_pending()

func _on_multi_changed() -> void:
	if _parked_until!=0 or _hits.is_empty():return
	# A finished 일괄 용해 leaves the mode after the checked items are gone:
	# the bag refresh that removal already requested rebuilds those slots
	# (without check marks); patching the stale ones here would fail.
	var model: Dictionary=_slots.entries()
	var owned: Variant=model.get("owned_by_reference")
	for reference: String in _hits:
		if not owned is Dictionary or not (owned as Dictionary).has(reference):return
	_on_selection_changed("")

## The bag armed or disarmed an item (single tap / timeout / use): update
## the original Label_Center marker on every built slot.
func refresh_actions() -> Dictionary:
	if not is_open():return _unsupported("source_inventory_view_not_open")
	var shown: int=0
	for reference: String in _hits:
		var result: Dictionary=_slots.refresh_action(_hits[reference].native_slot_scene,reference)
		if not result.get("ok",false):return result
		if not _slots.action_text(reference).is_empty():shown+=1
	return {"ok":true,"shown":shown}

func activate_selected(reference: String) -> Dictionary:
	if not is_open():return _unsupported("source_inventory_view_not_open")
	if move_pending():return _chrome.move_to(reference)
	if multi_pending():return {"ok":true,"multi":true,"use_requested":false}
	# The existing PointerTransfer/host decides double-tap or explicit use.
	return _slots.activate_existing_selection(reference)

func hit_at(viewport_point: Vector2) -> Dictionary:
	if not is_open() or not viewport_point.is_finite():return {}
	if _chrome.sort_blocks_point(viewport_point) or _detail_control_at(viewport_point):return {}
	for reference: String in _hits:
		var hit: Dictionary=_hits[reference]
		var control: Control=hit.control
		if not is_instance_valid(control) or not control.is_visible_in_tree():continue
		var local: Vector2=control.get_global_transform_with_canvas().affine_inverse()*viewport_point
		if not Rect2(Vector2.ZERO,control.size).has_point(local):continue
		if is_instance_valid(_bounds):
			var bounds_point: Vector2=_bounds.get_global_transform_with_canvas().affine_inverse()*viewport_point
			if not Rect2(Vector2.ZERO,_bounds.size).has_point(bounds_point):continue
		if not _inside_scroll_view(viewport_point):continue
		return hit.duplicate(true)
	return {}

func _inside_scroll_view(viewport_point: Vector2) -> bool:
	if not is_instance_valid(_scroll_content):return true
	var scroll: Variant=_scroll_content.get_parent()
	var area: Variant=scroll.call("input_control") if is_instance_valid(scroll) and scroll.has_method("input_control") else null
	if not area is Control or not is_instance_valid(area):return true
	return Rect2(Vector2.ZERO,area.size).has_point(area.get_global_transform_with_canvas().affine_inverse()*viewport_point)

func blocks_point(viewport_point: Vector2) -> bool:
	if is_open() and _chrome.sort_blocks_point(viewport_point):return true
	var bounds: Control=gesture_bounds()
	if not is_instance_valid(bounds) or not bounds.is_visible_in_tree() or not viewport_point.is_finite():return false
	return Rect2(Vector2.ZERO,bounds.size).has_point(bounds.get_global_transform_with_canvas().affine_inverse()*viewport_point)

func gesture_bounds() -> Control:
	return _bounds if is_open() else null

func name_hint_context(reference: String) -> Dictionary:
	if not is_open() or not _hits.has(reference):return {}
	var hit: Dictionary=_hits[reference]
	var control: Variant=hit.get("control")
	var scroll_offset: int=43832 if _native_capacity==8 else 55712
	var scroll_node: Variant=_inventory_scene.get("source_nodes").get(scroll_offset)
	var scroll: Variant=(scroll_node.get_meta("source_scroll") if scroll_node.has_meta("source_scroll") else null) if is_instance_valid(scroll_node) else null
	var bounds: Variant=scroll.input_control() if is_instance_valid(scroll) and scroll.has_method("input_control") else null
	if not control is Control or not is_instance_valid(control) or not bounds is Control or not is_instance_valid(bounds):return {}
	return {"ok":true,"reference":reference,"control":control,"scroll":bounds,"source_native":true}

func presentation() -> Dictionary:
	if _parked_until!=0:return {"partial_source_scene":true,"complete_screen_contract":false}
	return {"scene":_scene,"inventory_scene":_inventory_scene,"hit_controls":_hits.duplicate(true),"gesture_bounds":gesture_bounds(),"native_capacity":_native_capacity,"search":search_presentation(),"partial_source_scene":true,"complete_screen_contract":false}

func search_is_open() -> bool:
	return _search!=null and _search.is_open()

func search_presentation() -> Dictionary:
	return _search.presentation() if _search!=null else {}

func close_search() -> void:
	if _search!=null:_search.close()

func focus_search_at(point: Vector2) -> bool:
	return search_is_open() and _search.focus_input_at(point)

func search_blocks_point(point: Vector2) -> bool:
	return search_is_open() and _search.blocks_point(point)

func _open_search() -> void:
	cancel_move()
	if not is_open() or _native_capacity!=8 or _search==null:return
	var parent: Object=_parent.get_ref() if _parent!=null else null
	search_result=_search.open(parent) if parent!=null else _unsupported("source_inventory_search_parent_unavailable")

func _eligible_model() -> Dictionary:
	var bag: Object=_bag.get_ref() if _bag!=null else null
	if bag==null:return _unsupported("source_inventory_view_existing_bag_unavailable")
	if bag.get("detail_active")==true:return _unsupported("source_inventory_view_detail_not_supported")
	var branch: Dictionary=_owner_branch(bag)
	if not branch.get("ok",false):return branch
	var model: Dictionary=_slots.entries()
	if not model.get("ok",false):return _unsupported_result(model)
	model["native_capacity"]=branch.capacity
	model["expanded"]=branch.expanded
	model["slot_project_offset"]=44156 if branch.expanded else SLOT_SET
	model["authored_slot_offsets"]=EXTENSION_SLOT_OFFSETS.duplicate() if branch.expanded else SLOT_OFFSETS.duplicate()
	model["authored_variant"]="Nd_Slot_Extension" if branch.expanded else "Nd_Slot"
	return model

func _owner_branch(bag: Object) -> Dictionary:
	var capacity: int=0
	var grid: Variant=bag.get("item_grid")
	if is_instance_valid(grid) and grid is GridContainer:
		if grid.columns not in [4,8]:return _unsupported("source_inventory_view_owner_columns_not_authored")
		capacity=grid.columns
	var window: Node=bag.call("expand_window") if bag.has_method("expand_window") else null
	if window!=null and window.has_meta("expanded"):
		var expanded: Variant=window.get_meta("expanded")
		if not expanded is bool:return _unsupported("source_inventory_view_owner_expand_state_invalid")
		var declared_capacity: int=8 if expanded else 4
		if capacity!=0 and capacity!=declared_capacity:return _unsupported("source_inventory_view_owner_expand_state_not_synchronized")
		capacity=declared_capacity
	if capacity==0:return _unsupported("source_inventory_view_owner_expand_state_required")
	return {"ok":true,"capacity":capacity,"expanded":capacity==8,"basis":"existing owner grid.columns/window expanded metadata"}

func _stage(parent: Node, initial_open: bool) -> Dictionary:
	var started: int=FRAME_HITCH.now()
	var previous_probe: bool=_slots.profile_icon_owner
	_slots.profile_icon_owner=initial_open
	var before: Array=_memory_now() if initial_open else []
	# Each record is decoded once for its binder, its renderer and the list's
	# height.
	var reads: Dictionary={}
	_stage_reads=reads
	var result: Dictionary=_stage_impl(parent,initial_open,reads)
	_stage_reads=null
	_slots.profile_icon_owner=previous_probe
	FRAME_HITCH.detail("ui.inventory_stage",started)
	if initial_open: record_build_memory(before,_memory_now())
	return result

## [texture KB or -1 headless, node count, UI page cache KB].
static func _memory_now() -> Array:
	var tex: int=-1
	if DisplayServer.get_name()!="headless": tex=int(Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED))/1024
	var pages: int=int(preload("res://scripts/ui/original_ui/source_pack_page_cache.gd").owned_bytes())/1024
	return [tex,int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)),pages]

static func record_build_memory(before: Array, after: Array) -> void:
	if before.size()!=3 or after.size()!=3: return
	memory_probe.builds=int(memory_probe.builds)+1
	if int(before[0])>=0 and int(after[0])>=0:
		memory_probe.tex_kb=maxi(0,int(after[0])-int(before[0]))
		memory_probe.tex_kb_max=maxi(int(memory_probe.tex_kb_max),int(memory_probe.tex_kb))
	memory_probe.nodes=maxi(0,int(after[1])-int(before[1]))
	memory_probe.nodes_max=maxi(int(memory_probe.nodes_max),int(memory_probe.nodes))
	memory_probe.uipage_kb=maxi(0,int(after[2])-int(before[2]))
	memory_probe.uipage_kb_max=maxi(int(memory_probe.uipage_kb_max),int(memory_probe.uipage_kb))

func _stage_impl(parent: Node, initial_open: bool, reads: Dictionary) -> Dictionary:
	_stop_opening_lines()
	_refreshing=true
	var phase: int=FRAME_HITCH.now()
	var model: Dictionary=_eligible_model()
	phase=FRAME_HITCH.detail_next("ui.inventory_owner_model",phase)
	if not model.get("ok",false):
		_refreshing=false
		return _fallback(model) if is_open() else model
	var slot_offsets: Array[int]=[]
	slot_offsets.assign(model.authored_slot_offsets)
	var slot_set: int=model.slot_project_offset
	var columns: int=slot_offsets.size()
	var assignments: Dictionary={}
	var extra_rows: Array[Dictionary]=[]
	for index: int in range(model.current_display_rows.size()):
		var row: Dictionary=model.current_display_rows[index]
		var reference: Variant=row.get("reference")
		if not reference is String or reference.is_empty():
			_refreshing=false
			return _stage_failed(_unsupported("source_inventory_view_owner_reference_missing"))
		var line: int=index/columns
		if line==0:assignments[slot_offsets[index]]=reference
		else:
			while extra_rows.size()<line:extra_rows.append({})
			extra_rows[line-1][slot_offsets[index%columns]]=reference
	var slot_contract: Dictionary=_slots.build(slot_set,assignments,{"role":"source_scroll","input":Callable(self,"_forward_scroll_input")},model.authored_variant,model)
	if not slot_contract.get("ok",false):
		_refreshing=false
		return _stage_failed(_unsupported_result(slot_contract))
	# Build chrome from its own header only; the slot owner already provided
	# the complete, independent filtered inventory model for this stage.
	var chrome_started: int=FRAME_HITCH.now()
	var chrome: Dictionary=_chrome.build({},model.expanded,false,reads)
	FRAME_HITCH.detail("ui.inventory_chrome_bindings",chrome_started)
	if not chrome.get("ok",false):
		_refreshing=false
		return _stage_failed(_unsupported_result(chrome))
	var scope: Array[int]=[]
	scope.assign(chrome.source_node_offsets)
	for offset: int in slot_contract.source_node_offsets:
		if offset not in scope:scope.append(offset)
	var bindings: Dictionary=chrome.bindings.duplicate(true)
	for key: Variant in slot_contract.bindings:bindings[key]=slot_contract.bindings[key]
	var root_bindings: Dictionary={PROJECT:{"role":"project","source_node_offsets":scope,"bindings":bindings}}
	phase=FRAME_HITCH.detail_next("ui.inventory_bindings",phase)
	var next:=Scene.new()
	var result: Dictionary=next.configure_nodes(_pack,PARENT,[PROJECT],root_bindings,"",reads)
	phase=FRAME_HITCH.detail_next("ui.inventory_authored_tree",phase)
	if not result.get("ok",false):return _reject_staged(next,result)
	var child: Dictionary=next.project_player([PROJECT])
	if not child.get("ok",false):return _reject_staged(next,child)
	var inventory_scene: Node2D=child.player
	var hits: Dictionary={}
	for offset: int in slot_offsets:
		if not assignments.has(offset):continue
		var slot_player: Dictionary=next.project_player([PROJECT,slot_set,offset])
		if not slot_player.get("ok",false):return _reject_staged(next,slot_player)
		var native_slot: Node2D=slot_player.player
		var accepted: Dictionary={}
		if slot_contract.owner_results.has(offset):
			var owner_result: Dictionary=slot_contract.owner_results[offset]
			accepted=native_slot.set_bound_source_visual_result(Slots.ICON,owner_result)
			if not accepted.get("ok",false) or (not accepted.get("texture_assigned",false) and not accepted.get("source_scene_assigned",false)):return _reject_staged(next,{"ok":false,"code":"source_inventory_view_owned_icon_not_consumed","reference":assignments[offset],"owner_result":owner_result,"source_asset_result":accepted})
			result=native_slot.set_bound_visible(Slots.ICON,true)
			if not result.get("ok",false):return _reject_staged(next,result)
		var button_node: Variant=native_slot.get("source_nodes").get(Slots.BUTTON)
		var button: Variant=(button_node.get_meta("source_button") if button_node.has_meta("source_button") else null) if is_instance_valid(button_node) else null
		var control: Variant=button.get("_input_area") if is_instance_valid(button) else null
		if not control is Control:return _reject_staged(next,{"ok":false,"code":"source_inventory_view_original_slot_hit_control_missing","offset":offset})
		var reference: String=assignments[offset]
		var raw: Dictionary=(model.owned_by_reference[reference] as Dictionary).duplicate(true)
		_show_missing_icon_tooltip(control,slot_contract.missing_icon_titles.get(offset,""))
		hits[reference]={"from":"inventory","id":reference,"reference":reference,"entry":{"kind":"item","id":raw.get("name")},"owned_row":raw,"texture":accepted.get("texture"),"native_icon_scene":accepted.get("player"),"control":control,"button":control,"native_slot_scene":native_slot,"slot_project_offset":offset,"slot_set_project_offset":slot_set,"source_asset_evidence":accepted.get("evidence",{}),"use_on_single_click":false,"shown_selected":model.get("selected_reference")==reference,"shown_badge":_slots.badge_text(raw)}
	for reference: String in hits:
		var hit_control: Variant=hits[reference].get("control")
		if hit_control is Control:preload("res://scripts/ui/original_ui/source_button_router.gd").connect_list_input(hit_control,_forward_scroll_input)
		_slots.apply_bless_fx(hits[reference].native_slot_scene,reference)
	var bounds: Control=_source_consume_control(inventory_scene,int(chrome.background_offset))
	if bounds==null:return _reject_staged(next,{"ok":false,"code":"source_inventory_view_original_gesture_bounds_missing"})
	var previous: Node2D=_scene
	var playback: Dictionary=previous.playback_status() if is_instance_valid(previous) else {}
	if initial_open or bool(playback.get("playing",false)):
		result=next.play("Inventory_All_On",false)
		if not result.get("ok",false):return _reject_staged(next,result)
		if not initial_open:next.seek_frame(float(playback.get("frame",0)))
	else:next.seek_frame(float(playback.get("frame",17)))
	if model.expanded:
		# Apply the existing source extension clip's exact end state. No new
		# geometry is authored and no source loop/autoplay policy is inferred.
		inventory_scene.seek_frame(70.0)
		var refreshed: Dictionary=_chrome.refresh(inventory_scene,false)
		if not refreshed.get("ok",false):return _reject_staged(next,refreshed)
	else:
		# The normal (4-column) bag is the end state of the source
		# Fx_Extension_Off clip (75-86): Nd_BG is authored at alpha 0 and only
		# that clip brings it to 255, so without it the frame stayed invisible.
		inventory_scene.seek_frame(86.0)
		var refreshed_normal: Dictionary=_chrome.refresh(inventory_scene,false)
		if not refreshed_normal.get("ok",false):return _reject_staged(next,refreshed_normal)
	# Commit only after every owned row has its original slot, hit control and
	# existing owner texture. The complete current bag remains caller-owned.
	for reference: String in hits:
		var old: Dictionary=_hits.get(reference,{})
		if old.is_empty() or not is_instance_valid(old.get("native_slot_scene")):continue
		var reused: Dictionary=hits[reference].native_slot_scene.reuse_bound_source_scene_from(Slots.ICON,old.native_slot_scene,Slots.ICON)
		if reused.get("reused",false):hits[reference]["native_icon_scene"]=reused.player
	var previous_hits: Dictionary=_hits
	var kept_scroll: Variant=null
	if is_instance_valid(previous):
		# A refresh (selection, count change) rebuilds the scene: keep the
		# HUD's drawing order and the rows the player had scrolled to.
		next.z_index=previous.z_index
		if is_instance_valid(_scroll_content):kept_scroll=_scroll_content.position.y
	parent.add_child(next)
	# The bag stays open below windows opened after it (#1888): the rebuilt
	# scene takes the old scene's place among its siblings, never the top
	# (user report "강화할 때 가방 화면이 전환됐다 돌아왔다": every roll's count
	# refresh drew the new bag over the open enchant window).
	if is_instance_valid(previous) and previous.get_parent()==parent:parent.move_child(next,previous.get_index())
	_scene=next
	_inventory_scene=inventory_scene
	_hits=hits
	_bounds=bounds
	_native_capacity=int(model.native_capacity)
	_row_scenes.clear()
	_line_scenes.clear()
	_first_line_built=false
	_lines=extra_rows
	_line_slot_set=slot_set
	_line_offsets=slot_offsets
	_line_variant=str(model.authored_variant)
	_layout_rows=_row_keys(model)
	_layout=int(_layout_rows.layout)
	_marker_key=_marker_inputs()
	_bound_inputs=_owner_inputs()
	_bound_asset_key=_source_asset_key()
	_authored_assignments=assignments
	_bind_scroll(inventory_scene,slot_set,extra_rows.size())
	if kept_scroll!=null and is_instance_valid(_scroll_content):_scroll_content.position.y=clampf(float(kept_scroll),_scroll_bottom,_scroll_top)
	# Present the authored row on the opening input frame. Further visible
	# rows are mounted on successive frames using the same source bindings.
	phase=FRAME_HITCH.detail_next("ui.inventory_bind_slots",phase)
	# A refresh replaces the shown scene in this frame, so every row in view and
	# the partially visible edge row are built now. The second offscreen row is
	# not (523.1209: 460-494 ms per refresh after using an item from the bag);
	# scrolling still builds the full BUILD_LINES margin before it is reached.
	var lined: Dictionary=_sync_lines(model,previous_hits,COLD_OPEN_BUILD_LINES,0 if initial_open else -1)
	FRAME_HITCH.detail("ui.inventory_visible_lines",phase)
	if not lined.get("ok",false):
		_refreshing=false
		if is_instance_valid(previous) and not previous.is_queued_for_deletion():
			previous.hide()
			previous.queue_free()
		return _fallback(_unsupported_result(lined))
	stats.stages+=1
	_chrome.bind_presented(inventory_scene)
	if is_instance_valid(previous) and not previous.is_queued_for_deletion():
		previous.hide()
		previous.queue_free()
	_refreshing=false
	if lined.get("pending",false):_start_opening_lines(model)
	var shown: Dictionary=_open_result()
	native_scene_changed.emit(shown.duplicate(true))
	return shown

func _open_result() -> Dictionary:
	var shown: Dictionary=presentation()
	shown["ok"]=true
	shown["handled"]=true
	shown["assignments"]=_authored_assignments.duplicate()
	shown["expanded"]=_native_capacity==8
	shown["authored_slot_set_project"]=_line_slot_set
	shown["authored_variant"]=_line_variant
	shown["parent_contract"]=Chrome.parent_contract(PARENT)
	shown["logical_open_clip_consumption"]="one_shot_Inventory_All_On_5_17"
	return shown

func _reject_staged(scene: Node2D, reason: Dictionary) -> Dictionary:
	scene.free()
	_refreshing=false
	return _stage_failed(_unsupported_result(reason))

func _stage_failed(reason: Dictionary) -> Dictionary:
	return _fallback(reason) if is_open() else reason

func _fallback(reason: Dictionary) -> Dictionary:
	close(false)
	return_to_current_requested.emit(reason.duplicate(true))
	return reason

func _on_category_changed(model: Dictionary) -> void:
	if not is_open() or _refreshing: return
	# Repeating the same sort is still a request to show the first row.
	# Only sync the visible lines in this case, just like a manual scroll.
	if model.has("order_changed") and is_instance_valid(_scroll_content):
		var moved: bool = _scroll_content.position.y != _scroll_top
		_scroll_content.position.y = _scroll_top
		if not model.order_changed:
			if moved: _sync_scrolled_lines()
			return
	refresh()

func _on_selection_changed(_reference: String) -> void:
	if _parked_until!=0 or _hits.is_empty():return
	var tapped: bool=not _tap_model.is_empty()
	var model: Dictionary=_tap_model if tapped else _slots.entries()
	if not model.get("ok",false):
		_fallback(_unsupported_result(model))
		return
	var bag: Object=_bag.get_ref() if _bag!=null else null
	for reference: String in _hits:
		var result: Dictionary=_slots.refresh_slot(_hits[reference].native_slot_scene,reference,model)
		if not result.get("ok",false):
			_fallback(_unsupported_result(result))
			return
		_hits[reference]["shown_selected"]=bag!=null and bag.get("selected_item")==reference
		_hits[reference]["shown_badge"]=_slots.badge_text(model.owned_by_reference[reference])
	_marker_key=_marker_inputs()
	if tapped:
		# Every built slot was repainted for the new selection and markers.
		_bound_inputs[3]=bag.get("selected_item")
		_bound_inputs[4]=_marker_key
	_sync_glints()
	if _chrome!=null and is_instance_valid(_inventory_scene):_chrome.refresh_selected_controls(_inventory_scene)
	_sync_detail_control()
	selection_refreshed.emit()

func _clear_detail_control() -> void:
	var previous: Node2D=_detail_scene
	_detail_scene=null
	_detail_area=null
	_detail_reference=""
	_detail_slot=null
	if is_instance_valid(previous) and not previous.is_queued_for_deletion():
		previous.hide()
		previous.queue_free()

func _sync_detail_control() -> void:
	if not _detail_supported:return
	if _chrome.move_pending() or _chrome.multi_pending():
		_clear_detail_control()
		return
	var bag: Object=_bag.get_ref() if _bag!=null else null
	var picked: String=str(bag.get("selected_item")) if bag!=null else ""
	var slot: Node2D=_hits.get(picked,{}).get("native_slot_scene")
	if is_instance_valid(_detail_scene) and _detail_slot==slot and _detail_reference==picked:return
	_clear_detail_control()
	if picked.is_empty() or not is_instance_valid(slot):return
	var scene:=Scene.new()
	var built: Dictionary=scene.configure_nodes(_pack,Slots.SLOT_MEMBER,DETAIL_SCOPE,{DETAIL_BUTTON:{"role":"button","visible":true,"activate":Callable(self,"_open_slot_detail").bind(picked)}})
	if not built.get("ok",false):
		scene.free()
		return
	var button_node: Node2D=scene.source_nodes.get(DETAIL_BUTTON)
	var icon: Node2D=scene.source_nodes.get(DETAIL_ICON)
	var origin: Node2D=icon.get_node_or_null("SourceContentOrigin") if is_instance_valid(icon) else null
	var button: Node=button_node.get_meta("source_button") if is_instance_valid(button_node) and button_node.has_meta("source_button") else null
	var area: Control=button.get("_input_area") if is_instance_valid(button) else null
	if origin==null or area==null:
		scene.free()
		return
	# The slot player holds the whole row member at the row's origin: the
	# magnifier belongs beside this slot's own Btn, not on that origin.
	var own_button: Variant=slot.source_nodes.get(Slots.BUTTON)
	(own_button.get_parent() if is_instance_valid(own_button) else slot).add_child(scene)
	# The authored transparent detail button covers its whole shop slot.
	# In the bag the visible corner icon alone is interactive: the remaining
	# slot still owns taps, drags and the already established use gesture.
	var extent: Array=icon.get_meta("source_size",[30,30])
	var transform: Transform2D=(area.get_parent() as Node2D).get_global_transform().affine_inverse()*origin.get_global_transform()
	var a: Vector2=transform*Vector2(0,-float(extent[1]))
	var b: Vector2=transform*Vector2(float(extent[0]),0)
	area.position=a.min(b)
	area.size=(b-a).abs()
	_detail_scene=scene
	_detail_area=area
	_detail_reference=picked
	_detail_slot=slot

func _detail_control_at(point: Vector2) -> bool:
	return is_instance_valid(_detail_area) and _detail_area.is_visible_in_tree() and _inside_scroll_view(point) and Rect2(Vector2.ZERO,_detail_area.size).has_point(_detail_area.get_global_transform_with_canvas().affine_inverse()*point)

func detail_button_at(point: Vector2) -> Node:
	return _detail_area.get_parent() if _detail_control_at(point) and not _chrome.sort_blocks_point(point) else null

func _open_slot_detail(reference: String) -> Dictionary:
	var bag: Object=_bag.get_ref() if _bag!=null else null
	if bag==null or not is_open() or reference!=bag.get("selected_item") or not _hits.has(reference):return _unsupported("source_inventory_detail_selection_changed")
	return {"ok":bool(bag.call("open_item_info",reference)),"reference":reference}

func _on_native_closed() -> void:
	close()
	closed.emit()

func _forward_scroll_input(event: InputEvent) -> void:
	if _parked_until!=0:return
	source_scroll_input.emit(event)
	if not is_instance_valid(_scroll_content):return
	var pressed: Variant=null
	if event is InputEventScreenTouch:pressed=event.pressed
	elif event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT:pressed=event.pressed
	if pressed!=null:
		_scroll_dragging=bool(pressed)
		if _scroll_dragging:_scroll_moved=0.0
		return
	var delta: float=0.0
	if event is InputEventScreenDrag:delta=event.relative.y
	elif event is InputEventMouseMotion and _scroll_dragging:delta=event.relative.y
	elif event is InputEventMouseButton and event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
		delta=ROW_PITCH*(1.0 if event.button_index==MOUSE_BUTTON_WHEEL_UP else -1.0)
	if delta==0.0:return
	# Screen pixels to scroll-content units (the window is scaled).
	var scale_y: float=absf(_scroll_content.get_global_transform_with_canvas().get_scale().y)
	if scale_y>0.0 and not (event is InputEventMouseButton):delta/=scale_y
	_scroll_moved+=absf(delta)
	_scroll_content.position.y=clampf(_scroll_content.position.y+delta,_scroll_bottom,_scroll_top)
	_sync_scrolled_lines()

func _sync_scrolled_lines() -> Dictionary:
	_stop_opening_lines()
	var lined: Dictionary=_sync_lines()
	if not lined.get("ok",false):_fallback(_unsupported_result(lined))
	return lined

## A drag that the HUD's pointer transfer captured on a slot (it consumes
## the touch so the slot never sees it): move the rows by the finger's screen
## delta like a drag on the empty list. Returns the content offset after it.
func scroll_by(screen_delta_y: float) -> Dictionary:
	if not is_open() or not is_instance_valid(_scroll_content) or not is_finite(screen_delta_y):return _unsupported("source_inventory_view_scroll_unavailable")
	var delta: float=screen_delta_y
	var scale_y: float=absf(_scroll_content.get_global_transform_with_canvas().get_scale().y)
	if scale_y>0.0:delta/=scale_y
	_scroll_moved+=absf(delta)
	_scroll_content.position.y=clampf(_scroll_content.position.y+delta,_scroll_bottom,_scroll_top)
	var lined: Dictionary=_sync_scrolled_lines()
	if not lined.get("ok",false):return lined
	return {"ok":true,"position":_scroll_content.position.y,"top":_scroll_top,"bottom":_scroll_bottom}

## Rows below the authored one extend the original inner container; the
## content may move from its authored top position down to the last row.
func _bind_scroll(inventory_scene: Node2D, slot_set: int, extra_lines: int) -> void:
	_scroll_content=null
	var height_key: Array=[_bound_asset_key,slot_set]
	# A read that gave no height is tried again, as before.
	if height_key!=_scroll_height_key or _scroll_view_height<=0.0:
		_scroll_view_height=-1.0
		_scroll_height_key=height_key.duplicate(true)
	var row: Variant=inventory_scene.get("source_nodes").get(slot_set)
	if not row is Node2D:return
	var content: Node=row.get_parent()
	var row_offset: float=row.position.y
	while content!=null and content.name!="SourceOriginalScrollContent":
		if content is Node2D:row_offset+=(content as Node2D).position.y
		content=content.get_parent()
	if not content is Node2D:return
	_scroll_content=content
	_row_y=row_offset
	_scroll_top=content.position.y
	# The scroll node's origin is the view's bottom edge (Cocos bottom-left):
	# a content-local y is visible while y+content.position.y <= 0. The
	# authored row is at row_offset (negative: above the inner bottom).
	var last_row_bottom: float=row_offset+ROW_PITCH*float(extra_lines)+ROW_TAIL
	_scroll_bottom=minf(_scroll_top,-last_row_bottom)

## Lines [first, last] (1-based extra lines) within `margin` lines of the
## view at the current scroll; (1, 0) when there are none. The view is the
## original ScrollView's own height; without it every line counts.
func line_range(margin: int) -> Vector2i:
	if _lines.is_empty():return Vector2i(1,0)
	var height: float=_view_height()
	if not is_instance_valid(_scroll_content) or height<=0.0:return Vector2i(1,_lines.size())
	var position: float=_scroll_content.position.y
	# Content-local y of line L is _row_y+ROW_PITCH*L; it is in view while
	# -height <= y+position <= 0 (the scroll origin is the view's bottom).
	var first: int=ceili((-height-position-_row_y)/ROW_PITCH)-margin
	var last: int=floori((-position-_row_y)/ROW_PITCH)+margin
	return Vector2i(maxi(1,first),mini(_lines.size(),last))

var _row_y: float=0.0

func _view_height() -> float:
	if _scroll_view_height>=0.0:return _scroll_view_height
	if _pack==null:return 0.0
	# Also asked outside a stage, when a small bag gains its second line.
	var reads: Dictionary=_stage_reads if _stage_reads is Dictionary else {}
	var node: Dictionary=Facts.node(_pack,Slots.PARENT,int(Slots.PARENTS.get(_line_slot_set,0)),reads)
	var options: Dictionary=node.get("options",{})
	var size: Array=options.get("widgetOptions",options.get("nodeOptions",{})).get("size",[0,0])
	_scroll_view_height=float(size[1]) if size.size()>1 else 0.0
	return _scroll_view_height

func _start_opening_lines(model: Dictionary) -> void:
	_opening_line_model=model
	_opening_line_inputs=_owner_inputs()
	_opening_line_tree=_scene.get_tree()
	_opening_line_tree.process_frame.connect(_build_opening_line)

func _stop_opening_lines() -> void:
	if is_instance_valid(_opening_line_tree) and _opening_line_tree.process_frame.is_connected(_build_opening_line):
		_opening_line_tree.process_frame.disconnect(_build_opening_line)
	_opening_line_tree=null
	_opening_line_model={}
	_opening_line_inputs=[]

func _build_opening_line() -> void:
	if not is_open():
		_stop_opening_lines()
		return
	if _source_asset_key()!=_bound_asset_key:
		refresh()
		return
	var inputs: Array=_owner_inputs()
	if _opening_line_model.is_empty() or inputs.is_empty() or inputs!=_opening_line_inputs:
		var model: Dictionary=_eligible_model()
		if not model.get("ok",false):
			_fallback(model)
			return
		if _layout_key(model)!=_layout:
			refresh()
			return
		_opening_line_model=model
		_opening_line_inputs=inputs
	var started: int=FRAME_HITCH.now()
	var result: Dictionary=_sync_lines(_opening_line_model,{},COLD_OPEN_BUILD_LINES,1)
	FRAME_HITCH.detail("ui.inventory_open_line",started)
	if not result.get("ok",false):_fallback(_unsupported_result(result))
	elif not result.get("pending",false):_stop_opening_lines()

## Builds the lines that came near the view and frees those far from it.
## `model` (optional) is the owner snapshot to build from; `reuse` maps
## reference -> previous hit whose icon scene may be adopted.
func _sync_lines(model: Dictionary={}, reuse: Dictionary={}, build_margin: int=BUILD_LINES, build_limit: int=-1) -> Dictionary:
	if not is_instance_valid(_inventory_scene):return {"ok":true}
	var keep: Vector2i=line_range(KEEP_LINES)
	for line: Variant in _line_scenes.keys():
		if int(line)==0 or int(line)>=keep.x and int(line)<=keep.y:continue
		var old: Variant=_line_scenes[line]
		_line_scenes.erase(line)
		_row_scenes.erase(old)
		for reference: Variant in (_lines[int(line)-1] as Dictionary).values():_hits.erase(reference)
		if is_instance_valid(old):
			old.hide()
			old.queue_free()
		stats.lines_freed+=1
	var wanted: Vector2i=line_range(build_margin)
	var mounted: int=0
	var pending: bool=false
	if _first_line_built and not _line_scenes.has(0):
		if model.is_empty():
			model=_eligible_model()
			if not model.get("ok",false):return model
		var first: Dictionary=_build_line(0,model,reuse)
		if not first.get("ok",false):return first
	for line: int in range(wanted.x,wanted.y+1):
		if _line_scenes.has(line):continue
		if build_limit>=0 and mounted>=build_limit:
			pending=true
			break
		if model.is_empty():
			model=_eligible_model()
			if not model.get("ok",false):return model
		var built: Dictionary=_build_line(line,model,reuse)
		if not built.get("ok",false):return built
		mounted+=1
	_sync_glints()
	_sync_detail_control()
	return {"ok":true,"pending":pending}

## Only slots inside the list's view keep their bless glint running (the
## lines built beyond its edges are clipped away).
func _sync_glints() -> void:
	for reference: String in _hits:
		var icon: Variant=_hits[reference].native_slot_scene.source_nodes.get(Slots.ICON)
		if not icon is Node2D or Slots.BLESS_FX.shown_panel(icon).is_empty():continue
		Slots.BLESS_FX.set_in_view(icon,_icon_in_view(icon))

func _icon_in_view(icon: Node2D) -> bool:
	var at: Transform2D=icon.get_global_transform_with_canvas()
	var half: float=Slots.BLESS_FX.ICON_SIZE/2.0-1.0
	for corner: Vector2 in [Vector2(-half,-half),Vector2(half,-half),Vector2(-half,half),Vector2(half,half)]:
		if _inside_scroll_view(at*corner):return true
	return false

func _build_line(line: int, model: Dictionary, reuse: Dictionary) -> Dictionary:
	var assignments: Dictionary=_authored_assignments if line==0 else _lines[line-1]
	var phase: int=FRAME_HITCH.now()
	var authored_row: Variant=_inventory_scene.get("source_nodes").get(_line_slot_set)
	if not authored_row is Node2D or authored_row.get_parent()==null:return {"ok":false,"code":"source_inventory_view_original_row_missing"}
	var row_contract: Dictionary=_slots.build(_line_slot_set,assignments,{"role":"source_scroll","input":Callable(self,"_forward_scroll_input")},_line_variant,model)
	if not row_contract.get("ok",false):return row_contract
	phase=FRAME_HITCH.detail_next("ui.inventory_line_icons",phase)
	var row_binding: Dictionary=row_contract.bindings[_line_slot_set]
	var row_scope: Array[int]=[]
	row_scope.assign(row_binding.source_node_offsets)
	var row_scene:=Scene.new()
	var row_result: Dictionary=row_scene.configure_nodes(_pack,Slots.SET_MEMBER,row_scope,row_binding.bindings)
	if not row_result.get("ok",false):
		row_scene.free()
		return row_result
	phase=FRAME_HITCH.detail_next("ui.inventory_line_tree",phase)
	var hits: Dictionary={}
	var bag: Object=_bag.get_ref() if _bag!=null else null
	for offset: int in _line_offsets:
		if not assignments.has(offset):continue
		var row_slot: Dictionary=row_scene.project_player([offset])
		if not row_slot.get("ok",false):
			row_scene.free()
			return row_slot
		var row_native: Node2D=row_slot.player
		var row_accepted: Dictionary={}
		var row_reference: String=assignments[offset]
		if row_contract.owner_results.has(offset):
			var row_owner: Dictionary=row_contract.owner_results[offset]
			row_accepted=row_native.set_bound_source_visual_result(Slots.ICON,row_owner)
			if not row_accepted.get("ok",false) or (not row_accepted.get("texture_assigned",false) and not row_accepted.get("source_scene_assigned",false)):
				row_scene.free()
				return {"ok":false,"code":"source_inventory_view_owned_icon_not_consumed","reference":row_reference,"owner_result":row_owner,"source_asset_result":row_accepted}
			var shown: Dictionary=row_native.set_bound_visible(Slots.ICON,true)
			if not shown.get("ok",false):
				row_scene.free()
				return shown
		var row_button_node: Variant=row_native.get("source_nodes").get(Slots.BUTTON)
		var row_button: Variant=(row_button_node.get_meta("source_button") if row_button_node.has_meta("source_button") else null) if is_instance_valid(row_button_node) else null
		var row_control: Variant=row_button.get("_input_area") if is_instance_valid(row_button) else null
		if not row_control is Control:
			row_scene.free()
			return {"ok":false,"code":"source_inventory_view_original_slot_hit_control_missing","offset":offset}
		var row_raw: Variant=model.owned_by_reference.get(row_reference)
		if not row_raw is Dictionary:
			row_scene.free()
			return {"ok":false,"code":"source_inventory_view_owner_reference_missing","reference":row_reference}
		_show_missing_icon_tooltip(row_control,row_contract.missing_icon_titles.get(offset,""))
		hits[row_reference]={"from":"inventory","id":row_reference,"reference":row_reference,"entry":{"kind":"item","id":row_raw.get("name")},"owned_row":(row_raw as Dictionary).duplicate(true),"texture":row_accepted.get("texture"),"native_icon_scene":row_accepted.get("player"),"control":row_control,"button":row_control,"native_slot_scene":row_native,"slot_project_offset":offset,"slot_set_project_offset":_line_slot_set,"row":line,"source_asset_evidence":row_accepted.get("evidence",{}),"use_on_single_click":false,"shown_selected":bag!=null and bag.get("selected_item")==row_reference,"shown_badge":_slots.badge_text(row_raw)}
	row_scene.position=authored_row.position+Vector2(0.0,ROW_PITCH*float(line))
	authored_row.get_parent().add_child(row_scene)
	# Lines are drawn in their order, also when one is replaced later.
	var below: int=-1
	for other: int in _line_scenes:
		if other>line and is_instance_valid(_line_scenes[other]) and (below<0 or _line_scenes[other].get_index()<below):below=_line_scenes[other].get_index()
	if below>=0:row_scene.get_parent().move_child(row_scene,below)
	for reference: String in hits:
		var old: Dictionary=reuse.get(reference,{})
		if not old.is_empty() and is_instance_valid(old.get("native_slot_scene")):
			var reused: Dictionary=hits[reference].native_slot_scene.reuse_bound_source_scene_from(Slots.ICON,old.native_slot_scene,Slots.ICON)
			if reused.get("reused",false):hits[reference]["native_icon_scene"]=reused.player
		var control: Control=hits[reference].control
		preload("res://scripts/ui/original_ui/source_button_router.gd").connect_list_input(control,_forward_scroll_input)
		_slots.apply_bless_fx(hits[reference].native_slot_scene,reference)
		_hits[reference]=hits[reference]
	_line_scenes[line]=row_scene
	_row_scenes.append(row_scene)
	stats.line_builds+=1
	# A moving icon's own scene is mounted here.
	FRAME_HITCH.detail("ui.inventory_line_slots",phase)
	return {"ok":true,"line":line}

static func _show_missing_icon_tooltip(control: Control, title: String) -> void:
	if not title.is_empty():control.tooltip_text=title

## Everything the built slots take from the owner besides amounts, markers
## and selection: layout, the displayed order of references, each row
## (without its amount) and the physical item record behind it (without
## its stack quantity), and enhancement levels.
func _layout_key(model: Dictionary) -> int:
	return int(_row_keys(model).layout)

func _character_state() -> Variant:
	var bag: Object=_bag.get_ref() if _bag!=null else null
	return bag.get("character_state") if bag!=null else null

## What every slot depends on (_layout_key's head).
static func _layout_global(model: Dictionary, state: Variant) -> Array:
	return [model.get("expanded"),model.get("native_capacity"),state.get("enhancement_levels") if state is Dictionary else null]

## physical ID -> [locked item record, its hash]. A locked record cannot change
## in place, so the same record object has the same hash: a change of one item
## does not read every other item's record again. An unlocked one is read.
var _record_hashes: Dictionary={}

## One slot's identity besides its count and +N, which refresh_slot writes in
## place (_layout_key's per-row part).
static func _row_part(row: Dictionary, instances: Variant, known: Dictionary={}, kept: Dictionary={}) -> Array:
	var shown: Dictionary=row.duplicate()
	shown.erase("amount")
	var reference: String=str(row.get("reference",""))
	var physical: Variant=null
	if "@@@" in reference and instances is Dictionary:
		var id: String=reference.get_slice("@@@",1)
		physical=(instances as Dictionary).get(id)
		if physical is Dictionary:
			physical=(physical as Dictionary).duplicate()
			for quantity: String in QUANTITY_FIELDS:(physical as Dictionary).erase(quantity)
			var record: Variant=physical.get("record")
			if record is Dictionary:
				var before: Variant=known.get(id)
				var value: int=before[1] if before is Array and record.is_read_only() and is_same(before[0],record) else hash(record)
				if record.is_read_only():kept[id]=[record,value]
				physical["record"]=value
	return [shown,physical]

## {layout, global, rows: {reference: hash}} of `model`: `layout` is the
## whole key (global part plus every slot in display order); the per-reference
## hashes let a reopen tell which lines changed. Computed once per stage.
func _row_keys(model: Dictionary) -> Dictionary:
	var state: Variant=_character_state()
	var instances: Variant=state.get("item_instances",{}) if state is Dictionary else {}
	var rows: Dictionary={}
	var ordered: Array=[]
	var records: Dictionary={}
	for row: Dictionary in model.get("current_display_rows",[]):
		var part: int=hash(_row_part(row,instances,_record_hashes,records))
		rows[str(row.get("reference",""))]=part
		ordered.append(part)
	_record_hashes=records
	var global: int=hash(_layout_global(model,state))
	return {"layout":hash([global,ordered]),"global":global,"rows":rows}

## A native use advances the receipt's used count along with the visible
## remaining count. Neither changes slot identity, order or authored art.
const QUANTITY_FIELDS: Array[String] = [
	"source_native_stack_quantity", "source_native_stack_used_quantity",
	"source_reward_quantity", "source_awakening_quantity", "source_card_currency_quantity",
	"level", "source_native_event_enhance_rank", # the +N on the badge
]

## What a slot reads from the worn items: which item is worn where
## (lineage_inventory_ui._is_item_equipped: its physical ID and its name).
## Read from the records themselves each time, so an edit in place is seen.
static func worn_marks(equipped: Variant) -> Variant:
	if not equipped is Dictionary:return equipped
	var marks: Array=[]
	for slot: Variant in equipped:
		var worn: Variant=equipped[slot]
		marks.append_array([slot,worn.get("instance_id"),worn.get("name")] if worn is Dictionary else [slot,worn])
	return marks

func _marker_inputs() -> int:
	var bag: Object=_bag.get_ref() if _bag!=null else null
	var state: Variant=bag.get("character_state") if bag!=null else null
	if not state is Dictionary:return 0
	return hash([worn_marks(state.get("equipped_items")),state.get("equipped_ammo"),state.get("item_locks"),bag.get("item_notice_revision"),bag.call("extra_worn") if bag.has_method("extra_worn") else null])

static func _source_consume_control(scene: Node2D, offset: int) -> Control:
	var node: Variant=scene.get("source_nodes").get(offset)
	if not is_instance_valid(node):return null
	var origin: Node=node.get_node_or_null("SourceContentOrigin")
	if origin==null:return null
	for child: Node in origin.get_children():
		if child is Control and child.mouse_filter==Control.MOUSE_FILTER_STOP:return child
	return null

static func _unsupported(code: String) -> Dictionary:
	return {"ok":false,"handled":false,"code":code,"supported_native_capacities":[4,8],"partial_source_scene":true,"complete_screen_contract":false}

static func _unsupported_result(result: Dictionary) -> Dictionary:
	var reason: Dictionary=result.duplicate(true)
	reason["ok"]=false
	reason["handled"]=false
	reason["partial_source_scene"]=true
	reason["complete_screen_contract"]=false
	return reason
