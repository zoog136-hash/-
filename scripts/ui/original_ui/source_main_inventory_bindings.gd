extends RefCounted
## Native inventory chrome and existing bag controller only. Physical item
## selection/use/ownership/save and source slot placement remain their owners'.
const MEMBER="UI/FloatingUi/Inventory_All.csb"
const SHA256="c2c021fbc49f0699f2002a3f1cb73f523c3dd629bd1df567192dcb7f4da22293"
const CLOSE=31020
const TABS={"전체":[41748,40288],"장비":[38868,37448],"소모품":[36028,34608],"기타":[33196,31784]}
const GOLD_TEXT=13424
const CAPACITY_TEXT=12476
const StageReads=preload("res://scripts/ui/original_ui/source_stage_tree_reads.gd")
const FooterText=preload("res://scripts/ui/original_ui/source_text.gd")
const Metrics=preload("res://scripts/ui/original_ui/source_font_metrics.gd")
## Btn_Extension (펼치기) is not shown: user request 2027-01-01. Its authored
## place in the bottom row is the 상세보기 button's.
const EXTENSION_BUTTON=21648
const EXTENSION_PLACE=Vector2(-128.75079345703125,191.99989318847656)
const SEARCH_BUTTON=44780
const CLEAR_SEARCH_BUTTON=47700
const HAS_SEARCH=2
const HAS_SORT=4
const HAS_DELETE=8
const HAS_LOCK=16
const HAS_SORT_BUTTON=32
const HAS_CLEAR_SEARCH=64
const HAS_MOVE=128
const HAS_MOVE_CANCEL=256
const SORT_BUTTON=19772
const SORT_OPTIONS=1476
const SORT_BACKGROUND=11736
const DELETE_BUTTON=24648
const LOCK_BUTTON=26528
const MOVE_BUTTON=28988
const MOVE_CANCEL=17760
## Original multi-select (일괄 용해) branch: Btn_Delete_Multi shares the
## Btn_Delete position and enters the mode; Nd_Sub Btn_Cancel / Btn_Dissolve
## replace the bottom row while slots show their Common_Slot Sp_Check.
const DELETE_MULTI=22748
const MULTI_CANCEL=15940
const DISSOLVE_BUTTON=14108
const DISSOLVE_NORMAL=14716
const DISSOLVE_DISABLED=14160
const HAS_DELETE_MULTI=512
const HAS_MULTI_CANCEL=1024
const HAS_DISSOLVE=2048
const HAS_MULTI=HAS_DELETE_MULTI|HAS_MULTI_CANCEL|HAS_DISSOLVE
const DISSOLVE_SERVICE=preload("res://scripts/refine523/bless_refine523_service.gd")
const SORT_DEFAULT_DOWN={"expiry":false,"weight":true}
const SORT_KEYS={"expiry":8004,"weight":4764,"category":2864}
const SORT_LABELS: Array[int]=[10096,8780,6804,5540,3560,2968]
const SORT_ARROWS={"expiry":[[9764,8448],[9384,8116]],"weight":[[6472,5208],[6140,4876]]}
const FRAMES={
 false:{"parent":55184,"background":60672,"offsets":[60672,59888,59516,59136,58756,58376]},
 true:{"parent":43300,"background":54484,"offsets":[54484,53776,53404,53028,52648,52268,51888]}
}
# Both retained current523 parents declare this same named source clip.
# Choosing the application's parent/caller remains explicit; alpha0 is not
# evidence that the top-level source is unusable or should be replaced.
const PARENTS={
	"UI/FloatingUiScene.csb":{"sha256":"b689e91a9fc15eda9c35bed5b1073588a33a416a57890c293c531fe5c69ccbc8","project_offset":1572},
	"UI/FloatingUi/FloatingUiScene.csb":{"sha256":"70e58e33ecce971de43b558c1464620a799dd33ac6f98558a91401cb996bc14d","project_offset":9776}
}
signal model_changed(model: Dictionary)
signal search_requested
signal move_mode_changed
signal multi_changed
var _pack: RefCounted
var _inventory: WeakRef
var _scene: WeakRef
var _dismiss_presenter: Callable
var _sort_open: bool=false
var _sort_directions: Dictionary={}
var _move_reference: String=""
var _hud: WeakRef
var _multi_supported: bool=false
var _multi: bool=false
## Checked bag references, in tap order.
var _checked: Array[String]=[]


static func parent_contract(parent_member: String) -> Dictionary:
	if not PARENTS.has(parent_member):return _fail("source_main_inventory_explicit_parent_required")
	return {"ok":true,"member":parent_member,"sha256":PARENTS[parent_member].sha256,"project_offset":PARENTS[parent_member].project_offset,"child_member":MEMBER,"child_sha256":SHA256,"original_clip":{"name":"Inventory_All_On","start_frame":5,"end_frame":17},"loop_declared":false,"original_design_size":[1200,675],"requires_parent_timeline":true,"complete_screen_contract":false}

func configure(pack: RefCounted, hud: Node, dismiss_presenter: Callable=Callable(), include_rows: bool=true) -> Dictionary:
	if pack==null or pack.manifest.get("files",{}).get(MEMBER,{}).get("sha256","")!=SHA256:return _fail("source_main_inventory_identity_mismatch")
	if not is_instance_valid(hud):return _fail("source_main_inventory_hud_unavailable")
	var inventory_ui: Variant=hud.get("lineage_inventory_ui")
	if not is_instance_valid(inventory_ui):return _fail("source_main_inventory_existing_bag_required")
	for method: String in ["hide_inventory","_set_category"]:
		if not inventory_ui.has_method(method):return {"ok":false,"code":"source_main_inventory_existing_bag_api_missing","method":method}
	_pack=pack
	_hud=weakref(hud)
	_inventory=weakref(inventory_ui)
	_dismiss_presenter=dismiss_presenter
	return snapshot(include_rows)

func snapshot(include_rows: bool=true) -> Dictionary:
	var inventory_ui: Object=_live_inventory()
	if inventory_ui==null:return _fail("source_main_inventory_existing_bag_unavailable")
	var category: Variant=inventory_ui.get("category_filter")
	if not category is String or not TABS.has(category):return _fail("source_main_inventory_existing_category_unknown")
	var inventory: Variant=inventory_ui.get("inventory")
	var rows: Variant=inventory_ui.get("legacy_rows")
	if not inventory is Dictionary or not rows is Array:return _fail("source_main_inventory_existing_rows_unavailable")
	var model: Dictionary={"ok":true,"category":category,"selected_reference":inventory_ui.get("selected_item"),"partial_source_scene":true,"complete_screen_contract":false}
	if include_rows:
		model["inventory"]=inventory.duplicate(true)
		model["rows"]=rows.duplicate(true)
	# Use the existing bag's formatter/labels. No amount, capacity, stack,
	# ownership, item lookup or historical image-pack fallback is recreated.
	var state: Variant=inventory_ui.get("character_state")
	if state is Dictionary and typeof(state.get("gold"))==TYPE_INT and inventory_ui.has_method("_format_number"):
		model["gold_text"]=inventory_ui.call("_format_number",int(state.gold))
	var capacity: Variant=inventory_ui.get("capacity_label")
	if is_instance_valid(capacity) and capacity is Label:
		# Inventory_All Text_Number is an auto-sized, right-anchored slot count.
		# UIStaticTextData INVENTORY_ALL/ND_NUMBER/TEXT_NUMBER uses 120/120.
		# The legacy label sometimes also contains the HUD percentage.
		var count: String=capacity.text.get_slice(" · ",capacity.text.get_slice_count(" · ")-1)
		var fields: PackedStringArray=count.split("/")
		if fields.size()==2 and fields[0].strip_edges().is_valid_int() and fields[1].strip_edges().is_valid_int():
			model["capacity_text"]=fields[0].strip_edges()+"/"+fields[1].strip_edges()
	return model

## Inventory_All's whole record (the largest of the bag's) was decoded at every
## open only to learn which controls it has and what lies below the chosen
## ones. A pinned pack's answers are kept: [pack id, SHA], {wanted: present}
## and {chosen roots: [offsets, matches, root options]}.
var _layout_pack: Array=[]
var _layout_present: Dictionary={}
var _layout_chosen: Dictionary={}

## `reads`: this stage's own records (source_stage_tree_reads), so its renderer
## does not decode them again.
func build(remaining: Dictionary={}, expanded: bool=false, include_rows: bool=true, reads: Dictionary={}) -> Dictionary:
	if _pack==null or _pack.manifest.get("files",{}).get(MEMBER,{}).get("sha256","")!=SHA256:return _fail("source_main_inventory_identity_mismatch")
	var model: Dictionary=snapshot(include_rows)
	if not model.get("ok",false):return model
	# Scene trees are disk records on the installed pack, or detached copies
	# of an in-memory tree. Resolve the active scene at most once here.
	var layout: Dictionary=_pack.call("layout_source",MEMBER) if _pack.has_method("layout_source") else {}
	var separate_layout: bool=layout.get("nodeTree") is Dictionary
	var sha: Variant=_pack.get("manifest_sha256")
	var pinned: bool=not separate_layout and sha is String and (sha as String).length()==64
	var layout_pack: Array=[_pack.get_instance_id(),sha]
	if not pinned or layout_pack!=_layout_pack:
		_layout_pack=layout_pack
		_layout_present={}
		_layout_chosen={}
	# Known answers need no record; a question not asked before reads it below.
	var active: Dictionary={} if separate_layout or not _layout_chosen.is_empty() else StageReads.scene_record(_pack,MEMBER,reads)
	var tree: Dictionary=layout if separate_layout else active
	if _layout_chosen.is_empty() and not tree.get("nodeTree") is Dictionary:return _fail("source_main_inventory_original_layout_missing")
	# Received tab/close subtrees contain only their original Sprite icons
	# and title textures; they serialize no Text/TextBMFont literal children.
	# Do not manufacture text labels or bind nearby dynamic preview strings.
	var frame: Dictionary=FRAMES[expanded]
	var roots: Array[int]=[CLOSE]
	roots.append_array(frame.offsets)
	var bindings: Dictionary={CLOSE:{"role":"button","activate":Callable(self,"close")}}
	bindings[int(frame.background)]={"role":"consume"}
	bindings[int(frame.parent)]={"visible":true}
	var bag: Object=_live_inventory()
	var wants: int=0
	if expanded and _pack.manifest.get("scenes",{}).has("UI/FloatingUi/Inventory_Popup_Keypad.csb"):wants|=HAS_SEARCH
	if (wants & HAS_SEARCH) != 0 and bag != null and bag.has_method("clear_inventory_search"):wants|=HAS_CLEAR_SEARCH
	if bag.has_method("sort_inventory_source"):wants|=HAS_SORT|HAS_SORT_BUTTON
	if bag.has_method("request_selected_delete"):wants|=HAS_DELETE
	if bag.has_method("_toggle_lock"):wants|=HAS_LOCK
	if bag.has_method("move_inventory_before"):wants|=HAS_MOVE|HAS_MOVE_CANCEL
	if _dissolve_owner()!=null:wants|=HAS_MULTI
	# Full layout geometry and the permitted, filtered active scene may differ.
	# UI affordances must be admitted by the latter, never by layout alone.
	if separate_layout and wants!=0:active=_pack.scene(MEMBER)
	if not _layout_present.has(wants):
		if active.is_empty() and not separate_layout:
			active=StageReads.scene_record(_pack,MEMBER,reads)
			# A failed read is no answer to keep.
			if not active.get("nodeTree") is Dictionary:return _fail("source_main_inventory_original_layout_missing")
		_layout_present[wants]=_control_presence(active.get("nodeTree",{}),wants)
	var found: int=_layout_present[wants]
	# This entry belongs specifically to the authored extension branch.
	if found & HAS_SEARCH:
		roots.append(SEARCH_BUTTON)
		bindings[SEARCH_BUTTON]={"role":"button","activate":Callable(self,"_search_requested")}
		bindings[46132]={"role":"static_source_text"}
	if (found & (HAS_SEARCH | HAS_CLEAR_SEARCH)) == (HAS_SEARCH | HAS_CLEAR_SEARCH):
		roots.append(CLEAR_SEARCH_BUTTON)
		bindings[CLEAR_SEARCH_BUTTON] = {"role":"button", "activate":Callable(self, "clear_search")}
		bindings[48368] = {"role":"static_source_text"} # Btn_Reset_All/Normal/Label
		bindings[47752] = {"visible":false} # The enabled control uses the Normal label.
		bindings[47804] = {"role":"static_source_text"}
	if (found & (HAS_SORT|HAS_SORT_BUTTON))==(HAS_SORT|HAS_SORT_BUTTON):
		roots.append_array([SORT_BUTTON,SORT_OPTIONS])
		bindings[SORT_BUTTON]={"role":"button","activate":Callable(self,"toggle_sort")}
		bindings[SORT_OPTIONS]={"visible":_sort_open}
		bindings[1548]={"visible":false} # authored preview highlight, not a new input
		for field: String in SORT_KEYS:
			bindings[SORT_KEYS[field]]={"role":"button","activate":Callable(self,"sort_by").bind(field)}
		for offset: int in SORT_LABELS:bindings[offset]={"role":"static_source_text"}
		for field: String in SORT_ARROWS:
			var down: bool=bool(_sort_directions.get(field,SORT_DEFAULT_DOWN[field]))
			for offset: int in SORT_ARROWS[field][0]:bindings[offset]={"visible":down}
			for offset: int in SORT_ARROWS[field][1]:bindings[offset]={"visible":not down}
	if found & HAS_DELETE:
		roots.append(DELETE_BUTTON)
		var can_delete: bool=_selected_can_delete(bag,str(model.selected_reference))
		bindings[DELETE_BUTTON]={"role":"button","activate":Callable(self,"request_delete"),"displaystate":can_delete}
		_set_button_variants(bindings,25284,24700,false,can_delete)
	if found & HAS_LOCK:
		roots.append(LOCK_BUTTON)
		bindings[LOCK_BUTTON]={"role":"button","activate":Callable(self,"toggle_lock")}
		var locked: bool=_selected_is_locked(bag,str(model.selected_reference))
		_set_button_variants(bindings,27744,26584,locked,not str(model.selected_reference).is_empty())
		bindings[27164]={"visible":locked}
	if (found & (HAS_MOVE | HAS_MOVE_CANCEL)) == (HAS_MOVE | HAS_MOVE_CANCEL):
		var moving: bool=move_pending()
		var can_move: bool=not str(model.selected_reference).is_empty()
		roots.append_array([MOVE_BUTTON,MOVE_CANCEL])
		bindings[MOVE_BUTTON]={"role":"button","activate":Callable(self,"start_move"),"displaystate":can_move,"visible":not moving}
		bindings[29620]={"visible":can_move}
		bindings[29040]={"visible":not can_move}
		bindings[MOVE_CANCEL]={"role":"button","activate":Callable(self,"cancel_move"),"visible":moving}
		bindings[18420]={"role":"static_source_text"}
		bindings[17864]={"role":"static_source_text"}
		for offset: int in [LOCK_BUTTON,DELETE_BUTTON,SORT_BUTTON]:
			if bindings.has(offset):bindings[offset]["visible"]=not moving
	_multi_supported=(found & HAS_MULTI)==HAS_MULTI and (found & HAS_DELETE)!=0
	if not _multi_supported:
		_multi=false
		_checked.clear()
	if _multi_supported:
		roots.append_array([DELETE_MULTI,MULTI_CANCEL,DISSOLVE_BUTTON])
		bindings[DELETE_MULTI]={"role":"button","activate":Callable(self,"start_multi")}
		bindings[23388]={"visible":true}
		bindings[22800]={"visible":false}
		bindings[MULTI_CANCEL]={"role":"button","activate":Callable(self,"cancel_multi")}
		bindings[DISSOLVE_BUTTON]={"role":"button","activate":Callable(self,"dissolve_checked"),"displaystate":not _checked.is_empty()}
		for offset: int in [16600,16044,14768,14212]:bindings[offset]={"role":"static_source_text"}
		bindings[DISSOLVE_NORMAL]={"visible":true}
		bindings[DISSOLVE_DISABLED]={"visible":true}
	for offset: int in [LOCK_BUTTON,SORT_BUTTON,DELETE_BUTTON,MOVE_BUTTON]:
		if bindings.has(offset):bindings[offset]["visible"]=true
	var shown: Dictionary=_mode_visibility(str(model.selected_reference))
	for offset: int in shown:
		if bindings.has(offset):bindings[offset]["visible"]=shown[offset]
	for category: String in TABS:
		var variants: Array=TABS[category]
		for index: int in range(variants.size()):
			var offset: int=int(variants[index])
			roots.append(offset)
			bindings[offset]={"role":"button","activate":Callable(self,"select_category").bind(category),"visible":(model.category==category) if index==0 else (model.category!=category)}
	if model.has("gold_text"):
		roots.append(GOLD_TEXT)
		roots.append(13052)
		bindings[GOLD_TEXT]={"role":"source_text","text":model.gold_text}
	if model.has("capacity_text"):
		roots.append(CAPACITY_TEXT)
		bindings[CAPACITY_TEXT]={"role":"source_text","text":model.capacity_text}
	var chosen: String=str(roots)
	if not _layout_chosen.has(chosen):
		if not separate_layout:
			tree=StageReads.scene_record(_pack,MEMBER,reads)
			if not tree.get("nodeTree") is Dictionary:return _fail("source_main_inventory_original_layout_missing")
		var below: Array[int]=[]
		var counted: Dictionary={}
		for offset: int in roots:counted[offset]=0
		_collect_offsets(tree.nodeTree,counted,below,{},false)
		_layout_chosen[chosen]=[below,counted,tree.nodeTree.get("options",{}).duplicate(true)]
	var selected: Array[int]=_layout_chosen[chosen][0].duplicate()
	var matches: Dictionary=_layout_chosen[chosen][1]
	for offset: int in roots:
		if int(matches.get(offset,0))!=1:return {"ok":false,"code":"source_main_inventory_core_node_not_unique","offset":offset}
	for offset: int in selected:
		if not bindings.has(offset) and remaining.has(offset):bindings[offset]=remaining[offset].duplicate(true)
	return {"ok":true,"member":MEMBER,"sha256":SHA256,"source_node_offsets":selected,"bindings":bindings,"model":model,"expanded":expanded,"background_offset":frame.background,"branch_parent_offset":frame.parent,"original_variant_clip":{"name":"Fx_Extension_On","start_frame":40,"end_frame":70} if expanded else {},"native_parent_required":"original Inventory_All root and retained original ancestor chain","original_root_options":_layout_chosen[chosen][2].duplicate(true),"static_source_text_offsets":[],"partial_source_scene":true,"complete_screen_contract":false,"unresolved_fields":[{"field":"original_inventory_rows_and_slot_placement","scroll_offsets":[55712,43832],"slot_project_offsets":[56036,44156],"slot_member":"UI/FloatingUi/Inventory_Slot_Set.csb","missing":"owned row reference to original slot instance and position"}]}

func bind_presented(scene: Node2D) -> Dictionary:
	if not is_instance_valid(scene) or str(scene.get("source_member"))!=MEMBER:return _fail("source_main_inventory_scene_mismatch")
	_scene=weakref(scene)
	_fit_footer(scene)
	_mount_info_button(scene)
	return {"ok":true}

## --- 상세보기 (magnifier) ---
## Inventory_All.csb has no such button. The original client's other bag
## windows do, in the same bottom row (user request 2027-01-01): this is the
## Btn_ToolTip of Exchange_All.csb, whose nine-patch, 40 height and y -192 are
## the bag's own. Its "상세" caption is left out like on the bag's other
## icon-only buttons. It opens the selected item's existing detail.
const INFO_MEMBER="UI/FloatingUi/Exchange_All.csb"
const INFO_SHA256="983d95e9fbd63da71337dde3057d6e0483cad751287d5f3ee5663172238df67c"
const INFO_BUTTON=8152
const INFO_NORMAL=9104
const INFO_DISABLED=8204
const INFO_ICONS: Array[int]=[9160,8260]
## UITextData_Korean 76, "먼저 이동할 아이템을 선택하시오.", for this action.
const INFO_PICK_TEXT="먼저 상세 정보를 볼 아이템을 선택하시오."
## Width of the bag's own bottom buttons.
const ROW_WIDTH: float=60.0
var _info: Node2D

func info_button() -> Node2D:
	return _info.source_nodes[INFO_BUTTON] if is_instance_valid(_info) and not _info.is_queued_for_deletion() else null

## In the place of 펼치기, at the other buttons' size and pitch. A rebuilt bag
## takes the built button over instead of making another one.
func _mount_info_button(scene: Node2D) -> void:
	var last: Node2D=scene.source_nodes.get(SORT_BUTTON)
	if last==null or not _has_info_action() or (info_button()==null and not _build_info_button()):return
	var row: Node2D=last.get_parent()
	if _info.get_parent()==row:return
	if _info.get_parent()==null:row.add_child(_info)
	else:_info.reparent(row,false)
	_info.position+=EXTENSION_PLACE-row.to_local(info_button().global_position)
	refresh_selected_controls(scene)

func _has_info_action() -> bool:
	var bag: Object=_live_inventory()
	return bag!=null and bag.has_method("open_item_info")

func _build_info_button() -> bool:
	if _pack.manifest.get("files",{}).get(INFO_MEMBER,{}).get("sha256","")!=INFO_SHA256:return false
	var built: Node2D=preload("res://scripts/ui/original_ui/sprite_scene.gd").new()
	var scope: Array[int]=[INFO_BUTTON]
	scope.append_array(INFO_ICONS)
	var result: Dictionary=built.configure_nodes(_pack,INFO_MEMBER,scope,{
		INFO_BUTTON:{"role":"button","activate":Callable(self,"show_selected_info"),"displaystate":true,"visible":true},
		INFO_NORMAL:{"visible":true},INFO_DISABLED:{"visible":true}})
	if not result.get("ok",false):
		built.free()
		return false
	# Beside a caption the icon stands left of the centre; alone it is centred.
	for offset: int in INFO_ICONS:built.source_nodes[offset].position.x=0.0
	built.source_nodes[INFO_BUTTON].get_meta("source_button").fit_width(ROW_WIDTH)
	_info=built
	return true

func show_selected_info() -> Dictionary:
	var bag: Object=_live_inventory()
	if bag==null:return _fail("source_main_inventory_existing_bag_unavailable")
	close_sort()
	var reference: String=str(bag.get("selected_item"))
	if reference.is_empty() or not bag.get("sorted_references").has(reference):
		_notify(INFO_PICK_TEXT)
		return _fail("source_inventory_existing_selection_required")
	return {"ok":bool(bag.call("open_item_info",reference)),"reference":reference}

func _refresh_info_button(selected: bool) -> void:
	if info_button()==null or _info.get_meta("shown_for",-1)==int(selected)+2*int(move_pending() or _multi):return
	_info.set_meta("shown_for",int(selected)+2*int(move_pending() or _multi))
	_info.visible=not move_pending() and not _multi
	_info.set_bound_displaystate(INFO_BUTTON,selected)
	_info.set_bound_visible(INFO_NORMAL,selected)
	_info.set_bound_visible(INFO_DISABLED,not selected)

## Text_Volume is a fixed-width box; its empty space is not ink. Fit only
## when the actual gold and slot count strings would meet. Keep the
## authored left/right anchors and leave the original size at normal values.
static func _fit_footer(scene: Node2D) -> void:
	var left: Node=scene.source_nodes.get(GOLD_TEXT)
	var right: Node=scene.source_nodes.get(CAPACITY_TEXT)
	if left==null or right==null:return
	var gold:=left.get_meta("source_text") as FooterText
	var count:=right.get_meta("source_text") as FooterText
	if gold==null or count==null:return
	var a: String=gold.original_options.text
	var b: String=count.original_options.text
	if count.get_meta("footer_values",[])==[a,b]:return
	count.set_meta("footer_values",[a,b])
	var edge: float=count.original_size.x
	var span: float=gold.get_parent().to_local(count.get_parent().to_global(Vector2(edge,0))).x
	var width: float=Metrics.width(gold.original_font,a,int(gold.original_options.fontSize))+count.source_block().size.x
	var factor: float=minf(1.0,(span-8.0)/width) if span>8.0 and width>0.0 else 1.0
	gold.scale.x=factor
	count.scale.x=factor
	count.position.x=edge*(1.0-factor)

func _search_requested() -> Dictionary:
	search_requested.emit()
	return {"ok":true,"existing_search_requested":true,"game_state_written":false}

func clear_search() -> Dictionary:
	var bag: Object = _live_inventory()
	if bag == null or not bag.has_method("clear_inventory_search"):
		return _fail("source_inventory_search_existing_owner_unavailable")
	bag.call("clear_inventory_search")
	return {"ok":true}

func refresh_existing(scene: Node2D) -> Dictionary:
	if _pack==null or _pack.manifest.get("files",{}).get(MEMBER,{}).get("sha256","")!=SHA256:return _fail("source_main_inventory_identity_mismatch")
	# Header-only updates must not silently retain a field that disappeared,
	# or introduce text outside the originally constructed source scope.
	if not is_instance_valid(scene) or str(scene.get("source_member"))!=MEMBER:return _fail("source_main_inventory_scene_mismatch")
	var model: Dictionary=snapshot(false)
	if not model.get("ok",false):return model
	var nodes: Variant=scene.get("source_nodes")
	if not nodes is Dictionary:return _fail("source_main_inventory_existing_scope_unavailable")
	for entry: Array in [[GOLD_TEXT,"gold_text"],[CAPACITY_TEXT,"capacity_text"]]:
		if nodes.has(entry[0])!=model.has(entry[1]):return _fail("source_main_inventory_header_scope_changed")
	return _refresh_model(scene,model)

func refresh(scene: Node2D, include_rows: bool=true) -> Dictionary:
	if not is_instance_valid(scene) or str(scene.get("source_member"))!=MEMBER:return _fail("source_main_inventory_scene_mismatch")
	if not scene.has_method("set_bound_visible") or not scene.has_method("set_bound_text"):return _fail("source_main_inventory_scene_binding_api_missing")
	var model: Dictionary=snapshot(include_rows)
	if not model.get("ok",false):return model
	return _refresh_model(scene,model)

func _refresh_model(scene: Node2D, model: Dictionary) -> Dictionary:
	if not scene.has_method("set_bound_visible") or not scene.has_method("set_bound_text"):return _fail("source_main_inventory_scene_binding_api_missing")
	for category: String in TABS:
		for index: int in range(2):
			var result: Dictionary=scene.set_bound_visible(int(TABS[category][index]),(model.category==category) if index==0 else (model.category!=category))
			if not result.get("ok",false):return result
	for entry: Array in [[GOLD_TEXT,"gold_text"],[CAPACITY_TEXT,"capacity_text"]]:
		if model.has(entry[1]):
			var result: Dictionary=scene.set_bound_text(int(entry[0]),model[entry[1]])
			if not result.get("ok",false):return result
	_fit_footer(scene)
	# A long press selects through the bag itself; the selection's buttons
	# (trash, lock, move) follow it here as they do after a slot tap.
	refresh_selected_controls(scene)
	if _sort_open and scene.source_nodes.has(SORT_OPTIONS):_show_sort(scene,true)
	return {"ok":true,"model":model,"partial_source_scene":true,"complete_screen_contract":false}

static func _selected_is_locked(bag: Object, reference: String) -> bool:
	var state: Dictionary=bag.get("character_state") if bag.get("character_state") is Dictionary else {}
	return bool(state.get("item_locks",{}).get(reference,false))

static func _selected_can_delete(bag: Object, reference: String) -> bool:
	return not reference.is_empty() and (not bag.has_method("selected_can_delete_native") or bag.call("selected_can_delete_native"))

static func _set_button_variants(bindings: Dictionary, normal: int, inactive: int, locked: bool, selected: bool) -> void:
	bindings[normal]={"visible":selected and not locked}
	bindings[inactive]={"visible":not selected}

func refresh_selected_controls(scene: Node2D) -> void:
	var bag: Object=_live_inventory()
	if bag==null or not is_instance_valid(scene):return
	var reference: String=str(bag.get("selected_item"))
	var selected: bool=not reference.is_empty()
	var locked: bool=_selected_is_locked(bag,reference)
	var can_delete: bool=_selected_can_delete(bag,reference)
	if scene.source_nodes.has(DELETE_BUTTON):scene.set_bound_displaystate(DELETE_BUTTON,can_delete)
	if scene.source_nodes.has(MOVE_BUTTON):scene.set_bound_displaystate(MOVE_BUTTON,selected)
	for entry: Array in [[25284,can_delete],[24700,not can_delete],[27744,selected and not locked],[26584,not selected],[27164,selected and locked],[29620,selected],[29040,not selected]]:
		if scene.source_nodes.has(entry[0]):scene.set_bound_visible(entry[0],entry[1])
	_apply_mode(scene)

## Which bottom-row controls the current mode shows. Moving shows only
## Btn_Cancel_C; multi-select only Nd_Sub Btn_Cancel / Btn_Dissolve; otherwise
## Btn_Delete for a selected item and Btn_Delete_Multi with nothing selected.
func _mode_visibility(selected_reference: String) -> Dictionary:
	var moving: bool=move_pending()
	var idle: bool=not moving and not _multi
	var selected: bool=not selected_reference.is_empty()
	var has_checked: bool=not _checked.is_empty()
	return {
		DELETE_BUTTON:idle and (selected or not _multi_supported),
		DELETE_MULTI:idle and not selected,
		LOCK_BUTTON:idle,SORT_BUTTON:idle,MOVE_BUTTON:idle,
		MOVE_CANCEL:moving,
		MULTI_CANCEL:_multi,DISSOLVE_BUTTON:_multi,
		DISSOLVE_NORMAL:has_checked,DISSOLVE_DISABLED:not has_checked,
	}

func _apply_mode(scene: Node2D) -> void:
	if not is_instance_valid(scene):return
	var bag: Object=_live_inventory()
	var shown: Dictionary=_mode_visibility(str(bag.get("selected_item")) if bag!=null else "")
	for offset: int in shown:
		if scene.source_nodes.has(offset):scene.set_bound_visible(offset,shown[offset])
	if scene.source_nodes.has(DISSOLVE_BUTTON):scene.set_bound_displaystate(DISSOLVE_BUTTON,not _checked.is_empty())
	_refresh_info_button(bag!=null and not str(bag.get("selected_item")).is_empty())

## --- 일괄 용해 (multi-select) ---
func multi_supported() -> bool:
	return _multi_supported

func multi_pending() -> bool:
	return _multi

func checked_references() -> Array[String]:
	return _checked.duplicate()

func is_checked(reference: String) -> bool:
	return _multi and _checked.has(reference)

func start_multi() -> Dictionary:
	var bag: Object=_live_inventory()
	var scene: Node2D=_scene.get_ref() if _scene!=null else null
	if not _multi_supported or bag==null or not is_instance_valid(scene):return _fail("source_inventory_multi_unavailable")
	cancel_move()
	close_sort()
	if bag.has_method("close_item_info"):bag.call("close_item_info")
	if bag.has_method("disarm_item_action"):bag.call("disarm_item_action")
	_multi=true
	_checked.clear()
	_apply_mode(scene)
	_notify("용해할 아이템을 선택하시오.")
	multi_changed.emit()
	return {"ok":true,"multi":true}

func cancel_multi() -> Dictionary:
	if _multi:
		_multi=false
		_checked.clear()
		_apply_mode(_scene.get_ref() if _scene!=null else null)
		multi_changed.emit()
	return {"ok":true,"multi":false}

## A slot tap while multi-selecting: check or uncheck one physical item.
## Only items the original 용해 rule accepts can be checked; the refusal
## reason of that rule is shown otherwise.
func toggle_check(reference: String) -> Dictionary:
	if not _multi:return _fail("source_inventory_multi_unavailable")
	if _checked.has(reference):
		_checked.erase(reference)
	else:
		var world: Node=_world()
		var uid: String=reference.get_slice("@@@",1) if "@@@" in reference else ""
		var quote: Dictionary=DISSOLVE_SERVICE.dissolve_quote(world,[uid]) if world!=null and not uid.is_empty() else {"ok":false,"reason":"용해할 수 없는 아이템입니다."}
		if not quote.get("ok",false):
			var why: String=dissolve_refusal(quote)
			_notify(why)
			return {"ok":false,"reference":reference,"reason":why}
		_checked.append(reference)
	_apply_mode(_scene.get_ref() if _scene!=null else null)
	multi_changed.emit()
	return {"ok":true,"reference":reference,"checked":_checked.has(reference),"count":_checked.size()}

## The client's sentence for an item that cannot be dissolved
## (UIErrorTextData 17374, UITextData 21292); a lock keeps its own reason.
static func dissolve_refusal(quote: Dictionary) -> String:
	match str(quote.get("code","")):
		"equipped":return "장착 중인 아이템은 용해할 수 없습니다."
		"locked","amount_overflow":return str(quote.reason)
	return "용해할 수 없는 아이템입니다."

## Btn_Dissolve: the existing original 용해 confirmation for every checked
## item; its 확인 runs the existing atomic dissolve transaction.
func dissolve_checked() -> Dictionary:
	if not _multi or _checked.is_empty():
		_notify("용해할 아이템을 선택하시오.")
		return _fail("source_inventory_multi_nothing_checked")
	var owner: Object=_dissolve_owner()
	var world: Node=_world()
	if owner==null or world==null:return _fail("source_inventory_multi_unavailable")
	var uids: Array=[]
	for reference: String in _checked:uids.append(reference.get_slice("@@@",1))
	var finished: Callable=func(result: Dictionary) -> void:
		_notify(preload("res://scripts/ui/original_ui/source_main_dissolve_popup.gd").result_text(result))
		if result.get("ok",false):cancel_multi()
	var opened: Dictionary=owner.call("try_open_dissolve_confirm",world,uids,finished)
	if not opened.get("handled",opened.get("ok",false)):_notify(str(opened.get("reason","원본 용해 확인창을 열 수 없습니다.")))
	return opened

func _world() -> Node:
	var hud: Node=_hud.get_ref() if _hud!=null else null
	var world: Node=hud.get_parent() if is_instance_valid(hud) else null
	return world if is_instance_valid(world) and world.get("item_instances") is Dictionary else null

func _dissolve_owner() -> Object:
	var hud: Node=_hud.get_ref() if _hud!=null else null
	var owner: Variant=hud.get("original_main_ui_controller") if is_instance_valid(hud) else null
	if not owner is Object or not is_instance_valid(owner) or not owner.has_method("dissolve_confirm_available") or not owner.has_method("try_open_dissolve_confirm"):return null
	return owner if owner.call("dissolve_confirm_available") else null

func _notify(text: String) -> void:
	var hud: Node=_hud.get_ref() if _hud!=null else null
	if is_instance_valid(hud) and hud.has_method("show_message"):hud.call("show_message",text)

## UITextData_Korean 76 / 11232.
const MOVE_PICK_TEXT="먼저 이동할 아이템을 선택하시오."
const MOVE_PLACE_TEXT="이동할 장소를 선택하시오."

func move_pending() -> bool:
	return not _move_reference.is_empty()

func start_move() -> Dictionary:
	var bag: Object=_live_inventory()
	var scene: Node2D=_scene.get_ref() if _scene!=null else null
	if bag==null or not is_instance_valid(scene) or not scene.source_nodes.has(MOVE_CANCEL):return _fail("source_inventory_move_unavailable")
	var reference: String=str(bag.get("selected_item"))
	if reference.is_empty() or not bag.get("sorted_references").has(reference):
		_notify(MOVE_PICK_TEXT)
		return _fail("source_inventory_existing_selection_required")
	cancel_multi()
	close_sort()
	bag.call("close_item_info")
	bag.call("disarm_item_action")
	_move_reference=reference
	_refresh_move_controls(scene)
	_notify(MOVE_PLACE_TEXT)
	move_mode_changed.emit()
	return {"ok":true,"moving":true}

func cancel_move() -> Dictionary:
	if move_pending():
		_move_reference=""
		_refresh_move_controls(_scene.get_ref() if _scene!=null else null)
		move_mode_changed.emit()
	return {"ok":true,"moving":false}

func move_to(reference: String) -> Dictionary:
	if not move_pending():return _fail("source_inventory_move_unavailable")
	if _move_reference==reference:return {"ok":true,"moving":true}
	var source: String=_move_reference
	var bag: Object=_live_inventory()
	cancel_move()
	var changed: bool=bag!=null and bag.call("move_inventory_before",source,reference)
	if changed:model_changed.emit({"ok":true,"moved":source})
	return {"ok":true,"changed":changed}

func _refresh_move_controls(scene: Node2D) -> void:
	_apply_mode(scene)

func _sort_scene() -> Node2D:
	var scene: Variant=_scene.get_ref() if _scene!=null else null
	return scene if scene is Node2D and is_instance_valid(scene) and scene.source_nodes.has(SORT_OPTIONS) else null

## The extension clips finish AFTER Fx_Array_Off. A plain show() leaves
## the real sort controls at alpha zero although their hit boxes still work.
## Apply only this subtree's authored Fx_Array_On final keys. Seeking the
## entire inventory to frame 20 would also undo the selected bag width.
static func _show_sort(scene: Node2D, opened: bool) -> Dictionary:
	var result: Dictionary=scene.set_bound_visible(SORT_OPTIONS,opened)
	if not opened or not result.get("ok",false):return result
	var branch: Node2D=scene.source_nodes[SORT_OPTIONS]
	var endpoint: int=-1
	for clip: Dictionary in scene.source_tree.get("animationList",[]):
		if clip.name=="Fx_Array_On":endpoint=int(clip.endIndex)
	if endpoint<0:return result
	for track: Dictionary in scene.source_tree.action.timeLines:
		var target: Node2D=scene._tags.get(int(track.actionTag))
		if target==null or not branch.is_ancestor_of(target):continue
		for key: Dictionary in track.frames:
			var value: Dictionary=key.get("intFrame",{}) if track.property=="Alpha" else key.get("pointFrame",{})
			if int(value.get("frameIndex",-1))!=endpoint:continue
			if track.property=="Alpha":
				var color: Array=target.get_meta("source_rgba").duplicate()
				color[3]=int(value.value)
				target.set_meta("source_rgba",color)
			elif track.property=="Position":
				target.position=Vector2(value.postion[0],-value.postion[1])
	scene._sync_source_display(branch,scene._display_above(branch,scene._source_parent_display()))
	return result

func toggle_sort() -> Dictionary:
	var scene: Node2D=_sort_scene()
	if scene==null:return _fail("source_inventory_original_sort_unavailable")
	var bag: Object=_live_inventory()
	if bag!=null and bag.has_method("disarm_item_action"):bag.call("disarm_item_action")
	_sort_open=not _sort_open
	return _show_sort(scene,_sort_open)

func close_sort() -> void:
	_sort_open=false
	var scene: Node2D=_sort_scene()
	if scene!=null:scene.set_bound_visible(SORT_OPTIONS,false)

func sort_blocks_point(point: Vector2) -> bool:
	if not _sort_open:return false
	var scene: Node2D=_sort_scene()
	if scene==null:return false
	var background: Node2D=scene.source_nodes.get(SORT_BACKGROUND)
	var origin: Node2D=background.get_node_or_null("SourceContentOrigin") if is_instance_valid(background) else null
	if origin==null or not origin.is_visible_in_tree():return false
	var extent: Array=background.get_meta("source_size",[0,0])
	return Rect2(Vector2(0,-float(extent[1])),Vector2(float(extent[0]),float(extent[1]))).has_point(origin.get_global_transform_with_canvas().affine_inverse()*point)

func sort_by(field: String) -> Dictionary:
	var bag: Object=_live_inventory()
	if not _sort_open or bag==null or not SORT_KEYS.has(field):return _fail("source_inventory_original_sort_unavailable")
	var descending: bool=not bool(_sort_directions[field]) if _sort_directions.has(field) else bool(SORT_DEFAULT_DOWN.get(field,false))
	var changed: bool=bag.call("sort_inventory_source",field,descending)
	if SORT_ARROWS.has(field):
		_sort_directions[field]=descending
		if not changed:
			var scene: Node2D=_sort_scene()
			if scene!=null:
				for offset: int in SORT_ARROWS[field][0]: scene.set_bound_visible(offset,descending)
				for offset: int in SORT_ARROWS[field][1]: scene.set_bound_visible(offset,not descending)
	var result: Dictionary={"ok":true,"field":field,"descending":descending,"order_changed":changed}
	model_changed.emit(result)
	return result

func request_delete() -> Dictionary:
	var bag: Object=_live_inventory()
	return bag.call("request_selected_delete") if bag!=null else _fail("source_inventory_existing_bag_unavailable")

func toggle_lock() -> Dictionary:
	var bag: Object=_live_inventory()
	if bag==null or str(bag.get("selected_item")).is_empty():return _fail("source_inventory_existing_selection_required")
	bag.call("_toggle_lock")
	refresh_selected_controls(_scene.get_ref() if _scene!=null else null)
	return {"ok":true}

func select_category(category: String) -> Dictionary:
	var inventory_ui: Object=_live_inventory()
	if inventory_ui==null:return _fail("source_main_inventory_existing_bag_unavailable")
	if not TABS.has(category):return _fail("source_main_inventory_native_category_unknown")
	cancel_move()
	# This is the same handler used by the current bag's own category buttons.
	inventory_ui.call("_set_category",category)
	var scene: Object=_scene.get_ref() if _scene!=null else null
	var model: Dictionary=refresh(scene) if is_instance_valid(scene) else snapshot()
	if model.get("ok",false):model_changed.emit(model.duplicate(true))
	return model

## The wide bag. No button of the game calls it any more (see EXTENSION_BUTTON).
func toggle_expanded() -> Dictionary:
	var bag: Object=_live_inventory()
	if bag==null or not bag.has_method("_toggle_expanded"):return _fail("source_main_inventory_existing_expand_api_missing")
	# The same window renewal_inventory marks. No native width, capacity
	# cost, slot purchase or resize rule is recreated.
	if not bag.has_method("expand_window") or bag.call("expand_window")==null:return _fail("source_main_inventory_existing_expand_window_unavailable")
	cancel_move()
	bag.call("_toggle_expanded")
	var model: Dictionary=snapshot()
	if model.get("ok",false):model_changed.emit(model.duplicate(true))
	return model

## Find each requested exact source control in the allowed scene in one pass.
static func _control_presence(node: Dictionary, wanted: int) -> int:
	if wanted==0:return 0
	var offset: Variant=node.get("_offset")
	var found: int=0
	if offset==SEARCH_BUTTON:found|=HAS_SEARCH
	elif offset==CLEAR_SEARCH_BUTTON:found|=HAS_CLEAR_SEARCH
	elif offset==SORT_OPTIONS and _has_sort_children(node):found|=HAS_SORT
	elif offset==SORT_BUTTON:found|=HAS_SORT_BUTTON
	elif offset==DELETE_BUTTON:found|=HAS_DELETE
	elif offset==LOCK_BUTTON:found|=HAS_LOCK
	elif offset==MOVE_BUTTON:found|=HAS_MOVE
	elif offset==MOVE_CANCEL:found|=HAS_MOVE_CANCEL
	elif offset==DELETE_MULTI:found|=HAS_DELETE_MULTI
	elif offset==MULTI_CANCEL:found|=HAS_MULTI_CANCEL
	elif offset==DISSOLVE_BUTTON:found|=HAS_DISSOLVE
	for child: Dictionary in node.get("children",[]):
		var pending: int=wanted & ~found
		if pending==0:break
		found|=_control_presence(child,pending)
	return found & wanted

static func _has_sort_children(node: Dictionary) -> bool:
	var present: Dictionary={}
	for child: Dictionary in node.get("children",[]):present[int(child.get("_offset",0))]=true
	for offset: int in SORT_KEYS.values():
		if not present.has(offset):return false
	return true

func close() -> Dictionary:
	var inventory_ui: Object=_live_inventory()
	if inventory_ui==null:return _fail("source_main_inventory_existing_bag_unavailable")
	inventory_ui.call("hide_inventory")
	_multi=false
	_checked.clear()
	var scene: Object=_scene.get_ref() if _scene!=null else null
	_scene=null
	if _dismiss_presenter.is_valid():_dismiss_presenter.call()
	elif is_instance_valid(scene):scene.queue_free()
	return {"ok":true,"closed":true,"game_state_written":false}

func _live_inventory() -> Object:
	return _inventory.get_ref() if _inventory!=null else null

static func _collect_offsets(node: Dictionary, matches: Dictionary, selected: Array[int], seen: Dictionary, inside: bool) -> void:
	var offset: int=int(node.get("_offset",-1))
	var root: bool=matches.has(offset)
	if root:matches[offset]+=1
	var retain: bool=inside or root
	if retain and not seen.has(offset):
		seen[offset]=true
		selected.append(offset)
	for child: Dictionary in node.get("children",[]):_collect_offsets(child,matches,selected,seen,retain)

static func _fail(code: String) -> Dictionary:
	return {"ok":false,"code":code}
