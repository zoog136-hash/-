extends RefCounted
## Two original PageViews, each displaying the existing game's current page
## through the original five-slot Layout. No page count, gesture or use policy.
const Scene=preload("res://scripts/ui/original_ui/sprite_scene.gd")
const Bindings=preload("res://scripts/ui/original_ui/source_main_quickslot_bindings.gd")
const Images=preload("res://scripts/ui/original_ui/source_main_quickslot_images.gd")
const BLESS_FX=preload("res://scripts/ui/original_ui/source_item_bless_fx.gd")
const ROOT="UI/QuickSlotScene.csb"
const ROOT_SHA="a62e6450247e2ae8e4c0e0588417d443fe08a45c54606c6050d267528b33ceff"
const ALL="UI/Main/Hud_QuickSlot_All.csb"
const ALL_SHA="670667993e83ff50068ec78156818f009972ba81ac30d162abfbe127be999088"
const PROJECT=3572
const PAGE_VIEWS: Array[int]=[2260,1732]
const PANEL=124
const BUTTON=20348
const ICON=18488
var _pack: RefCounted
var _hud: WeakRef
var _parent: WeakRef
var _bindings: RefCounted
var _scene: Node2D
var _hits: Dictionary={}
var _pages: Array[Control]=[]
var _identity: Array=[]
var _busy: bool=false
## Visible slot -> the owner's picture of its entry, and the slots that show an
## open stage's own picture just now (slot -> SpellClass).
var _visuals: Dictionary={}
var _stage_shown: Dictionary={}
## SpellClass -> its picture, so that a combo of AUTO reads it once.
var _stage_visuals: Dictionary={}
var _chat_button: Control

# Bind only the original chat button and its icon in Hud_QuickSlot_All.
# Keep both pages working if a smaller pack omits the chat components.
func _mount_chat(root: Node2D) -> void:
	_chat_button = null
	if not _pack.manifest.get("scenes",{}).has("UI/FloatingUi/Chat_All.csb"): return
	var chat := Scene.new()
	var result := chat.configure_project(_pack, ROOT, PROJECT, {6632:{"role":"button","activate":_open_chat}}, [6632,6680])
	if not result.get("ok",false) or not chat.source_nodes[6632].has_meta("source_button"):
		chat.free()
		return
	root.add_child(chat)
	_chat_button = chat.source_nodes[6632].get_meta("source_button")._input_area

func _open_chat() -> Dictionary:
	var owner: Node = _hud.get_ref()
	if not is_instance_valid(owner) or owner.active_section != "": return {"ok":false}
	owner.open_combat_log(true)
	return {"ok":true}


func configure(pack: RefCounted, hud: Node, image_provider: Callable) -> Dictionary:
	if pack==null or not is_instance_valid(hud):return _fail("source_quickslot_existing_host_required")
	for spec: Array in [[ROOT,ROOT_SHA],[ALL,ALL_SHA]]:
		if pack.manifest.get("files",{}).get(spec[0],{}).get("sha256")!=spec[1]:return _fail("source_quickslot_original_parent_identity_mismatch")
	_pack=pack
	_hud=weakref(hud)
	_bindings=Bindings.new()
	return _bindings.configure(pack,hud,image_provider)

func open(parent: Node) -> Dictionary:
	if not is_instance_valid(parent):return _fail("source_quickslot_existing_canvas_required")
	_parent=weakref(parent)
	return _stage(parent)

## Not drawn and no touch, with every page and entry as it is (오림의 흔적).
## The chat button goes with them: its original place lies on the run's second
## attack skill slot.
var _shown: bool=true

func set_shown(shown: bool) -> void:
	_shown=shown
	if is_instance_valid(_scene):_scene.visible=shown

func is_open() -> bool:
	return is_instance_valid(_scene) and not _scene.is_queued_for_deletion() and _scene.is_inside_tree()

func close() -> void:
	var previous: Node2D=_scene
	_scene=null
	_hits.clear()
	_pages.clear()
	_identity.clear()
	if is_instance_valid(previous) and not previous.is_queued_for_deletion():
		previous.hide()
		previous.queue_free()

func refresh() -> Dictionary:
	if _busy:return {"ok":true,"handled":is_open(),"refresh_pending":true}
	var parent: Object=_parent.get_ref() if _parent!=null else null
	if parent==null:return _fail("source_quickslot_canvas_unavailable")
	var model: Dictionary=_bindings.snapshot()
	if not model.get("ok",false):return _decline(model)
	if not is_open() or not _matches_identity(model):return _stage(parent)
	for row: Dictionary in model.rows:
		var hit: Dictionary=_hits.get(int(row.visible_index),{})
		if hit.is_empty():return _decline(_fail("source_quickslot_registered_slot_unavailable"))
		var result: Dictionary=_bindings._refresh_snapshot_row(hit.native_slot_scene,row)
		if not result.get("ok",false):return _decline(result)
		apply_bless_fx(hit.native_slot_scene,row.entry)
	_show_stages(model.rows)
	return {"ok":true,"handled":true,"partial_source_scene":true,"complete_screen_contract":false}

## A skill that can be pressed again (다크 디멘션 89262, 쉐도우 그랩 66251, 체인 그랩
## 66753, 사이드 그랩(레퀴엠) 62704) shows that spell's own IconID, without the
## reuse that still runs beneath it. Only the picture of the slot is changed,
## once as the stage opens and once as it is gone; the entry, its identity and
## what a press does stay as they are.
func _show_stages(rows: Array) -> void:
	var hud: Node=_hud.get_ref() if _hud!=null else null
	var world: Node=hud.get_parent() if hud!=null else null
	var skills: Variant=world.get("original_skills") if world!=null else null
	if not skills is Object or not skills.has_method("stage_spell"):return
	if skills.stages.is_empty() and _stage_shown.is_empty():return
	for row: Dictionary in rows:
		var visible: int=int(row.visible_index)
		var spell: int=skills.stage_spell(str(row.entry.get("skill_id",row.entry.get("id","")))) if row.entry.get("kind")=="skill" else 0
		var slot: Node2D=_hits[visible].native_slot_scene
		if spell!=int(_stage_shown.get(visible,0)):
			if spell>0 and not _stage_visuals.has(spell):_stage_visuals[spell]=_bindings.stage_visual(spell)
			var visual: Dictionary=_stage_visuals[spell] if spell>0 else _visuals.get(visible,{})
			# Without a picture of its own the slot keeps the skill's.
			if spell>0:
				if not visual.is_empty():slot.cover_bound_source_scene(ICON,visual)
			elif not slot.uncover_bound_source_scene(ICON) and not visual.is_empty():slot.set_bound_source_visual_result(ICON,visual)
			if spell>0:_stage_shown[visible]=spell
			else:_stage_shown.erase(visible)
		if spell>0:
			Bindings.update_cooldown_shade(slot,0.0)
			slot.set_bound_visible(Bindings.COOLDOWN,false)

## All entries and pages are unchanged during an authenticated count update.
## Refresh only the affected control through the existing scene identity check.
func refresh_counted_slots(indices: Array[int]) -> bool:
	if _busy or not is_open(): return false
	for visible: int in indices:
		var hit: Dictionary = _hits.get(visible, {})
		if hit.is_empty(): return false
		var row: Dictionary = {"visible_index":visible, "absolute_index":hit.slot,
			"page_index":hit.page_index, "entry":hit.shown_entry}
		if not _bindings.refresh_slot(hit.native_slot_scene,row).get("ok",false): return false
		apply_bless_fx(hit.native_slot_scene,row.entry)
	return true

## Original Fx_Item_Bless glint on a blessed item's quick slot icon, the same
## as its bag slot (source_item_bless_fx.gd); removed for any other entry.
## Returns the shown panel ("" for none).
func apply_bless_fx(slot_scene: Node2D, entry: Dictionary) -> String:
	if not is_instance_valid(slot_scene):return ""
	var nodes: Variant=slot_scene.get("source_nodes")
	var icon: Variant=nodes.get(ICON) if nodes is Dictionary else null
	if not icon is Node2D:return ""
	var record: Dictionary={}
	if entry.get("kind")=="item" and (icon as Node2D).visible:
		var hud: Node=_hud.get_ref() if _hud!=null else null
		record=Images.item_record(hud,entry)
	return BLESS_FX.apply(icon,record)

func bless_fx_panel(visible_index: int) -> String:
	var scene: Variant=_hits.get(visible_index,{}).get("native_slot_scene") if is_open() else null
	if not is_instance_valid(scene):return ""
	var icon: Variant=scene.get("source_nodes").get(ICON)
	var fx: Node=(icon as Node).get_parent().get_node_or_null(BLESS_FX.NODE_NAME) if icon is Node2D else null
	return str(fx.get_meta("panel","")) if fx!=null else ""

func hit_at(viewport_point: Vector2) -> Dictionary:
	if not is_open() or not viewport_point.is_finite():return {}
	var hud: Node=_hud.get_ref() if _hud!=null else null
	if hud==null:return {}
	for visible: int in _hits:
		var hit: Dictionary=_hits[visible]
		if not _contains(hit.control,viewport_point) or not _contains(_pages[int(visible/5)],viewport_point):continue
		# A game update may precede the next UI refresh. Never start a gesture
		# with a newly selected page/entry behind stale original pixels.
		var entries: Variant=hud.get("quickslot_entries")
		if not entries is Array or int(hud.call("quickslot_index",visible))!=int(hit.slot) or int(hit.slot)>=entries.size() or entries[int(hit.slot)]!=hit.get("shown_entry",hit.entry):return {}
		var world: Node=hud.get_parent()
		var current: Variant=world.get("quickslots") if world!=null else null
		if not current is Array or int(hit.slot)>=current.size() or current[int(hit.slot)]!=hit.entry:return {}
		return hit.duplicate(true)
	return {}

func control_for(visible_index: int) -> Control:
	return _hits.get(visible_index,{}).get("control") if is_open() else null

func blocks_point(viewport_point: Vector2) -> bool:
	if not is_open():return false
	if is_instance_valid(_chat_button) and _contains(_chat_button, viewport_point):return true
	for control: Control in _pages:
		if _contains(control,viewport_point):return true
	return false

## Viewport rectangle of both shown quick slot pages (left and right group),
## empty when none is shown. The 퀵슬롯 등록 window stays above it.
func band_rect() -> Rect2:
	var band:=Rect2()
	if not is_open():return band
	for control: Control in _pages:
		if not is_instance_valid(control) or not control.is_visible_in_tree():continue
		var xf: Transform2D=control.get_global_transform_with_canvas()
		var rect:=Rect2(xf.origin,control.size*xf.get_scale()).abs()
		band=rect if not band.has_area() else band.merge(rect)
	return band

func _stage(parent: Node) -> Dictionary:
	_busy=true
	var model: Dictionary=_bindings.snapshot()
	if not model.get("ok",false):return _decline(model)
	var contracts: Array[Dictionary]=[]
	for group: int in range(PAGE_VIEWS.size()):
		var contract: Dictionary=_bindings.build_group(group)
		if not contract.get("ok",false):return _decline(contract)
		contracts.append(contract)
	var root_bindings: Dictionary={PROJECT:{"role":"project","source_node_offsets":PAGE_VIEWS,"bindings":{}}}
	for offset: int in PAGE_VIEWS:
		root_bindings[PROJECT].bindings[offset]={"role":"source_pages","input":Callable(self,"_page_input")}
	var next:=Scene.new()
	var result: Dictionary=next.configure_nodes(_pack,ROOT,[PROJECT],root_bindings)
	if not result.get("ok",false):return _reject(next,result)
	var all: Dictionary=next.project_player([PROJECT])
	if not all.get("ok",false):return _reject(next,all)
	var hits: Dictionary={}
	var visuals: Dictionary={}
	var page_inputs: Array[Control]=[]
	var hud: Node=_hud.get_ref()
	var host: Node=hud.get_parent()
	var raw_slots: Variant=host.get("quickslots")
	for group: int in range(contracts.size()):
		var contract: Dictionary=contracts[group]
		var page_node: Variant=all.player.get("source_nodes").get(PAGE_VIEWS[group])
		var pages: Variant=(page_node.get_meta("source_pages") if page_node.has_meta("source_pages") else null) if is_instance_valid(page_node) else null
		if not is_instance_valid(pages):return _reject(next,_fail("source_quickslot_original_page_view_unavailable"))
		var scope: Array[int]=[]
		scope.assign(contract.source_node_offsets)
		var page:=Scene.new()
		result=page.configure_nodes(_pack,contract.member,scope,contract.bindings)
		if not result.get("ok",false):page.free();return _reject(next,result)
		result=pages.register_original_page(page,PANEL,int(model.pages[group]))
		if not result.get("ok",false):page.free();return _reject(next,result)
		result=pages.set_page_index(int(model.pages[group]))
		if not result.get("ok",false):return _reject(next,result)
		page_inputs.append(pages.input_control())
		page_inputs[-1].gui_input.connect(_page_tap.bind(page_inputs[-1]))
		for index: int in range(contract.rows.size()):
			var row: Dictionary=contract.rows[index]
			var offset: int=contract.slot_project_offsets[index]
			var slot: Dictionary=page.project_player([offset])
			if not slot.get("ok",false):return _reject(next,slot)
			var texture: Texture2D
			if contract.owner_results.has(offset):
				var uploaded: Dictionary=slot.player.set_bound_source_visual_result(ICON,contract.owner_results[offset])
				var assigned: bool=uploaded.get("ok",false) and (uploaded.get("texture_assigned",false) or uploaded.get("source_scene_assigned",false))
				if assigned:
					visuals[int(row.visible_index)]=contract.owner_results[offset]
					texture=uploaded.get("texture")
					result=slot.player.set_bound_visible(ICON,true)
					if not result.get("ok",false):return _reject(next,result)
				elif row.entry.get("kind")!="item":return _reject(next,uploaded)
				# Every bag item may occupy a slot (user 2026-12-05). An item icon
				# this slot cannot take stays blank like an unavailable one; it
				# never takes down both original pages with every registration.
			if float(row.cooldown_ratio)>0.0:Bindings.update_cooldown_shade(slot.player,float(row.cooldown_ratio))
			apply_bless_fx(slot.player,row.entry)
			var button_node: Variant=slot.player.get("source_nodes").get(BUTTON)
			var button: Variant=(button_node.get_meta("source_button") if button_node.has_meta("source_button") else null) if is_instance_valid(button_node) else null
			var control: Variant=button.get("_input_area") if is_instance_valid(button) else null
			if not control is Control:return _reject(next,_fail("source_quickslot_original_slot_control_unavailable"))
			# The item's name, not its bag key (" · 원본#N", "@@@uid").
			if row.entry.get("kind")=="item":control.tooltip_text=preload("res://scripts/ui/source523_item_identity.gd").plain_text(str(row.entry.get("id","")))
			var raw: Dictionary=raw_slots[row.absolute_index] if raw_slots is Array and int(row.absolute_index)<raw_slots.size() and raw_slots[row.absolute_index] is Dictionary else row.entry
			hits[int(row.visible_index)]={"from":"quick","slot":row.absolute_index,"visible":row.visible_index,"page_index":row.page_index,"entry":raw.duplicate(true),"shown_entry":row.entry.duplicate(true),"texture":texture,"control":control,"source_native":true,"native_slot_scene":slot.player}
	# Mount both groups together. Unavailable item icons leave active slots blank.
	var previous: Node2D=_scene
	for visible: int in hits:
		var old: Dictionary=_hits.get(visible,{})
		if old.is_empty() or old.get("slot")!=hits[visible].slot or not is_instance_valid(old.get("native_slot_scene")):continue
		var old_entry: Dictionary=old.shown_entry.duplicate(true)
		var new_entry: Dictionary=hits[visible].shown_entry.duplicate(true)
		old_entry.erase("auto")
		new_entry.erase("auto")
		if old_entry!=new_entry:continue
		hits[visible].native_slot_scene.reuse_bound_source_scene_from(ICON,old.native_slot_scene,ICON)
	_mount_chat(next)
	next.visible=_shown
	parent.add_child(next)
	_scene=next
	_hits=hits
	_visuals=visuals
	_stage_shown={}
	_stage_visuals={}
	_pages=page_inputs
	_identity=_model_identity(model)
	if is_instance_valid(previous) and not previous.is_queued_for_deletion():previous.hide();previous.queue_free()
	_busy=false
	return {"ok":true,"handled":true,"visible_slots":hits.size(),"current_pages":model.pages.duplicate(),"page_layout_basis":"Cocos2d-x3.6 UIPageView","host_template_registration":true,"original_client_registration_sequence_confirmed":false,"partial_source_scene":true,"complete_screen_contract":false}

func _page_input(_event: InputEvent) -> void:
	# PointerTransfer owns actual capture, page swipe, hold, assignment and use.
	pass

## The page area lies over the HUD's page numbers 1-5 and took their touches:
## a tap that starts and ends on one number turns to that page.
var _page_number: Button

func _page_tap(event: InputEvent, area: Control) -> void:
	if not (event is InputEventScreenTouch or (event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT)):return
	var at: Vector2=area.get_global_transform_with_canvas()*event.position
	var found: Button=null
	var hud: Variant=_hud.get_ref() if _hud!=null else null
	for number: Button in (hud.quick_page_buttons if is_instance_valid(hud) and "quick_page_buttons" in hud else []):
		if number.is_visible_in_tree() and not number.disabled and Rect2(Vector2.ZERO,number.size).has_point(number.get_global_transform_with_canvas().affine_inverse()*at):found=number
	if event.pressed:_page_number=found
	else:
		if found!=null and found==_page_number:found.pressed.emit()
		_page_number=null

func _reject(next: Node2D, result: Dictionary) -> Dictionary:
	next.free()
	return _decline(result)

func _decline(result: Dictionary) -> Dictionary:
	_busy=false
	close()
	var declined: Dictionary=result.duplicate(true)
	declined["handled"]=false
	return declined

static func _model_identity(model: Dictionary) -> Array:
	var identity: Array=[model.pages.duplicate()]
	for row: Dictionary in model.rows:identity.append([row.visible_index,row.absolute_index,row.entry.duplicate(true)])
	return identity

func _matches_identity(model: Dictionary) -> bool:
	# _identity owns the deep snapshot taken when the scene was staged. Compare
	# the fresh validated model directly; unchanged refreshes need no second
	# deep copy of every entry or retained copy of the unused presentation rows.
	if _identity.size()!=model.rows.size()+1 or _identity[0]!=model.pages:return false
	for index: int in range(model.rows.size()):
		var row: Dictionary=model.rows[index]
		var previous: Array=_identity[index+1]
		if previous[0]!=row.visible_index or previous[1]!=row.absolute_index or previous[2]!=row.entry:return false
	return true

static func _contains(control: Control, point: Vector2) -> bool:
	return is_instance_valid(control) and control.is_visible_in_tree() and Rect2(Vector2.ZERO,control.size).has_point(control.get_global_transform_with_canvas().affine_inverse()*point)

static func _fail(code: String) -> Dictionary:
	return {"ok":false,"handled":false,"code":code}
