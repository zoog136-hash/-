extends RefCounted
## Exact original main-menu controls route into existing HUD/World entry points.
## No new menu layout, inventory ownership, skills or shop logic is implemented.
const BagUnits=preload("res://scripts/loot/carried_weight523.gd")
const MEMBER="UI/Main/Hud_TopMenu.csb"
const SHA256="0b0fd7d02b604924dfb1a16f9ef35d71c0e1cfd19e634028b72837499a75ae85"
const MAIN_PROJECT=13420
const INVENTORY=31392
const INVENTORY_NOTICE=31076
const HUD_ATLAS="UI/UI_Resource/Atlas_Hud.plist"
const SKILL=29848
const STORE=35008
const ALL=37304
const ALL_OFF=36572
const QUEST=27996
const WEIGHT_TEXT=32360
const WEIGHT_BACKGROUND=33104
const WEIGHT_FILL=32780
const RadialFill=preload("res://scripts/ui/original_ui/source_radial_fill.gd")
# The pinned 55x50 Hud_InvenGauge.png has transparent ends (first covered
# texel at 30.62 degrees, last at 329.38 in normalized UV coordinates).
const GAUGE_GAP_TURN=30.0/360.0
## Label_Penalty (무게패널티): shown from PENALTY_SHOWN_PERCENT carried weight.
const WEIGHT_PENALTY=32008
const PENALTY_SHOWN_PERCENT=50
const WEIGHT_RULE=preload("res://scripts/combat/weight_penalty523.gd")
const CORE_ROOT_OFFSETS: Array[int]=[37304,31392,29848,35008,34596,29528]
const HEADER_GROUPS: Array[int]=[33604,30624,28768,26572]
var _pack: RefCounted
var _hud: WeakRef

func configure(pack: RefCounted, hud: Node) -> Dictionary:
	if not is_instance_valid(hud):return _fail("source_main_menu_hud_unavailable")
	if not hud.has_signal("inventory_pressed") or not hud.has_method("open_skills") or not hud.has_method("open_shop"):return _fail("source_main_menu_existing_hud_api_missing")
	if pack==null or pack.manifest.get("files",{}).get(MEMBER,{}).get("sha256","")!=SHA256:return _fail("source_main_menu_identity_mismatch")
	_pack=pack
	_hud=weakref(hud)
	return {"ok":true}

func build(remaining: Dictionary={}) -> Dictionary:
	if _pack==null or _pack.manifest.get("files",{}).get(MEMBER,{}).get("sha256","")!=SHA256:return _fail("source_main_menu_identity_mismatch")
	if _live_hud()==null:return _fail("source_main_menu_hud_unavailable")
	var bindings: Dictionary=remaining.duplicate(true)
	bindings[INVENTORY]={"role":"button","activate":Callable(self,"open_inventory")}
	bindings[SKILL]={"role":"button","activate":Callable(self,"open_skills")}
	bindings[STORE]={"role":"button","activate":Callable(self,"open_shop")}
	return {"ok":true,"member":MEMBER,"sha256":SHA256,"bindings":bindings,"bound_button_offsets":[INVENTORY,SKILL,STORE],"unresolved_fields":["remaining_original_top_menu_controls_and_display_roles"],"complete_screen_contract":false}

func core_source_offsets(include_quest: bool=true) -> Dictionary:
	if _pack==null or _pack.manifest.get("files",{}).get(MEMBER,{}).get("sha256","")!=SHA256:return _fail("source_main_menu_identity_mismatch")
	var layout: Dictionary=_pack.call("layout_source",MEMBER) if _pack.has_method("layout_source") else {}
	var distinct_layout: bool=layout.get("nodeTree") is Dictionary
	var active: Dictionary=_pack.scene(MEMBER)
	var tree: Dictionary=layout if distinct_layout else active
	if not tree.get("nodeTree") is Dictionary:return _fail("source_main_menu_original_layout_missing")
	# The active scene, not separate layout geometry, admits optional controls.
	var active_tree: Dictionary=active.get("nodeTree",{})
	var roots: Array[int]=CORE_ROOT_OFFSETS.duplicate()
	if _pack.manifest.get("atlases",{}).get(HUD_ATLAS,{}).get("frames",{}).has("Hud_IconNew.png") and not _source_node(active_tree,INVENTORY_NOTICE).is_empty():
		roots.append(INVENTORY_NOTICE)
	if include_quest:
		roots.append(QUEST)
		roots.append(27336)
	# An older partial pack has no weight text in its activated source scope.
	# It must continue to build the same functioning core buttons unchanged.
	var weight: Dictionary={"ok":false,"code":"source_main_menu_weight_not_in_pack_scope"}
	if not _source_node(active_tree,WEIGHT_TEXT).is_empty():
		weight=_weight_display()
		# The character sheet can arrive after the menu has mounted.
		roots.append(WEIGHT_TEXT)
		if not _source_node(active_tree,WEIGHT_BACKGROUND).is_empty():roots.append(WEIGHT_BACKGROUND)
		if _pack.manifest.get("atlases",{}).get(HUD_ATLAS,{}).get("frames",{}).has("Hud_InvenGauge.png") and not _source_node(active_tree,WEIGHT_FILL).is_empty():roots.append(WEIGHT_FILL)
		if not _source_node(active_tree,WEIGHT_PENALTY).is_empty():roots.append(WEIGHT_PENALTY)
	var matches: Dictionary={}
	var selected: Array[int]=[]
	_collect_offsets(tree.nodeTree,roots,matches,selected,false)
	for offset: int in roots:
		if int(matches.get(offset,0))!=1:return {"ok":false,"code":"source_main_menu_core_node_not_unique","offset":offset}
	return {"ok":true,"source_node_offsets":selected,"optional_weight":weight,"partial_source_scene":true,"complete_screen_contract":false}

func build_core(include_quest: bool=true, remaining: Dictionary={}) -> Dictionary:
	var hud: Object=_live_hud()
	if hud==null:return _fail("source_main_menu_hud_unavailable")
	if not hud.has_signal("menu_pressed"):return _fail("source_main_menu_existing_menu_signal_missing")
	if include_quest and not hud.has_method("open_quests"):return _fail("source_main_menu_existing_quest_method_missing")
	var scope: Dictionary=core_source_offsets(include_quest)
	if not scope.get("ok",false):return scope
	var built: Dictionary=build(remaining)
	if not built.get("ok",false):return built
	var bindings: Dictionary={}
	for offset: int in scope.source_node_offsets:
		if built.bindings.has(offset):bindings[offset]=built.bindings[offset].duplicate(true)
	bindings[ALL]={"role":"button","activate":Callable(self,"open_menu")}
	if INVENTORY_NOTICE in scope.source_node_offsets:bindings[INVENTORY_NOTICE]={"visible":_inventory_notice_pending()}
	for offset: int in [34596,29528]:bindings[offset]={"role":"static_source_text"}
	if WEIGHT_TEXT in scope.source_node_offsets:
		var available: bool=scope.optional_weight.get("ok",false)
		bindings[WEIGHT_TEXT]={"role":"source_text","text":scope.optional_weight.get("text",""),"visible":available}
		# Hide the full serialized foreground until its live mask is ready.
		if WEIGHT_FILL in scope.source_node_offsets:bindings[WEIGHT_FILL]={"visible":false}
		if WEIGHT_BACKGROUND in scope.source_node_offsets:bindings[WEIGHT_BACKGROUND]={"visible":available}
	if WEIGHT_PENALTY in scope.source_node_offsets:
		var penalty: Dictionary=weight_penalty()
		# The label is authored touchable: a tap opens the bag, as 가방 does.
		bindings[WEIGHT_PENALTY]={"role":"source_text","text":str(penalty.get("text","")),"visible":bool(penalty.get("shown",false)),"input":Callable(self,"_penalty_input")}
	var buttons: Array[int]=[ALL,INVENTORY,SKILL,STORE]
	if include_quest:
		bindings[QUEST]={"role":"button","activate":Callable(self,"open_quests")}
		bindings[27336]={"role":"static_source_text"}
		buttons.append(QUEST)
	return {"ok":true,"member":MEMBER,"sha256":SHA256,"source_node_offsets":scope.source_node_offsets,"bindings":bindings,"bound_button_offsets":buttons,"optional_weight":scope.optional_weight,"weight_connected":scope.optional_weight.get("ok",false),"partial_source_scene":true,"complete_screen_contract":false,"unresolved_fields":["original_remaining_top_menu_modes_and_controls_excluded_from_scope","original_weight_penalty_post_paid_restart_contracts"]}

func refresh_presented(scene: Node2D) -> Dictionary:
	if not is_instance_valid(scene) or scene.get("source_member")!=MEMBER:return _fail("source_main_menu_scene_mismatch")
	var nodes: Variant=scene.get("source_nodes")
	if not nodes is Dictionary or not nodes.has(WEIGHT_TEXT):return {"ok":true,"weight_connected":false,"code":"source_main_menu_weight_not_in_presented_scope"}
	var weight: Dictionary=_weight_display()
	if not weight.get("ok",false):
		# Do not leave a last value or serialized 88% as current information.
		for offset: int in [WEIGHT_TEXT,WEIGHT_BACKGROUND,WEIGHT_FILL,WEIGHT_PENALTY]:
			if nodes.has(offset):scene.set_bound_visible(offset,false)
		return {"ok":true,"weight_connected":false,"unresolved_weight":weight}
	var updated: Dictionary=scene.set_bound_text(WEIGHT_TEXT,weight.text)
	if not updated.get("ok",false):return updated
	updated=scene.set_bound_visible(WEIGHT_TEXT,true)
	if not updated.get("ok",false):return updated
	if nodes.has(WEIGHT_BACKGROUND):scene.set_bound_visible(WEIGHT_BACKGROUND,true)
	if nodes.has(WEIGHT_FILL):
		weight.gauge_fill_connected=_apply_weight_fill(nodes[WEIGHT_FILL],weight.percent)
	if nodes.has(WEIGHT_PENALTY):
		var penalty: Dictionary=weight_penalty()
		if penalty.get("shown",false):scene.set_bound_text(WEIGHT_PENALTY,str(penalty.text))
		scene.set_bound_visible(WEIGHT_PENALTY,bool(penalty.get("shown",false)))
	return {"ok":true,"weight_connected":true,"weight_display":weight,"complete_screen_contract":false}

# NC mobile HUD shows the arc starting at lower left and reaching the top
# near 50%. Sp_Gauge is already rotated 180 degrees. Keep the mask in the
# sprite's own UV space without changing other source radial gauges.
static func _apply_weight_fill(node: Node2D, percent: int) -> bool:
	var sprite: Sprite2D=node.get_meta("source_sprite") if node.has_meta("source_sprite") else null
	var fraction:=clampf(percent/100.0,0.0,1.0)
	var fill:=lerpf(GAUGE_GAP_TURN,1.0-GAUGE_GAP_TURN,fraction)
	if not RadialFill.apply(sprite,fill):
		node.visible=false
		return false
	var material:=sprite.material as ShaderMaterial
	if material.get_shader_parameter("start_turn")!=0.0:
		material.set_shader_parameter("start_turn",0.0)
	sprite.self_modulate=node.get_meta("source_display_color",Color.WHITE)
	node.visible=percent>0
	return true

func refresh_inventory_notice(scene: Node2D) -> void:
	if not is_instance_valid(scene):return
	var notice: Node2D=scene.source_nodes.get(INVENTORY_NOTICE)
	if is_instance_valid(notice):notice.visible=_inventory_notice_pending()

func _inventory_notice_pending() -> bool:
	var hud: Object=_live_hud()
	var bag: Variant=hud.get("lineage_inventory_ui") if hud!=null else null
	return is_instance_valid(bag) and bag.get("new_items_pending")==true

## Label_Penalty from the carried weight: hidden under 50%, 행동불가 above the
## original 82% limit unless the character attacks at any weight.
func weight_penalty() -> Dictionary:
	var hud: Object=_live_hud()
	var bag: Variant=hud.get("lineage_inventory_ui") if hud!=null else null
	var state: Variant=bag.get("character_state") if is_instance_valid(bag) else null
	if not state is Dictionary:return {"shown":false}
	var capacity: int=int(state.get("max_weight",state.get("carrying_capacity",0)))
	var free: bool=state.get(WEIGHT_RULE.FREE_KEY,false)
	if state.has("carried_points"):
		return penalty_for(roundi(float(state.carried_points)*1000000),capacity*1000000,free)
	return penalty_for(int(state.get("current_weight",0)),capacity,free)

func _penalty_input(event: InputEvent) -> void:
	var released: bool=(event is InputEventScreenTouch or event is InputEventMouseButton) and not event.pressed
	if released:open_inventory()

static func penalty_for(weight: int, capacity: int, free: bool=false) -> Dictionary:
	if capacity<=0:return {"shown":false}
	var percent: float=100.0*float(weight)/float(capacity)
	if percent<PENALTY_SHOWN_PERCENT:return {"shown":false,"percent":percent}
	var unable: bool=not free and WEIGHT_RULE.above(weight,capacity)
	return {"shown":true,"percent":percent,"text":WEIGHT_RULE.TEXT.original(WEIGHT_RULE.UNABLE_LABEL) if unable else "무게패널티 없음","unable":unable}

func _weight_display() -> Dictionary:
	var hud: Object=_live_hud()
	if hud==null:return _fail("source_main_menu_hud_unavailable")
	var bag: Variant=hud.get("lineage_inventory_ui")
	if not is_instance_valid(bag):return _fail("source_main_menu_weight_owner_missing")
	var state: Variant=bag.get("character_state")
	if not state is Dictionary:return _fail("source_main_menu_current_weight_not_supplied")
	var points: Variant=state.get("carried_points",state.get("current_weight"))
	var capacity: Variant=state.get("max_weight",state.get("carrying_capacity"))
	if not _actual_number(points) or points<0:return _fail("source_main_menu_current_weight_not_supplied")
	if not _actual_number(capacity) or capacity<=0:return _fail("source_main_menu_weight_capacity_not_supplied")
	# Hud_TopMenu Label_Percentage owns the integer %. Use the existing
	# bag truncation without mutating the off-screen legacy controls.
	var percent: int=int(BagUnits.displayed_percent(float(points),float(capacity)))
	return {"ok":true,"text":"%d%%" % percent,"source_offset":WEIGHT_TEXT,"percent":percent,"gauge_fill_connected":false}

static func _source_node(node: Dictionary, offset: int) -> Dictionary:
	if node.get("_offset")==offset:return node
	for child: Dictionary in node.get("children",[]):
		var found: Dictionary=_source_node(child,offset)
		if not found.is_empty():return found
	return {}

static func _actual_number(value: Variant) -> bool:
	return typeof(value) in [TYPE_INT,TYPE_FLOAT] and is_finite(float(value))

static func _collect_offsets(node: Dictionary, roots: Array[int], matches: Dictionary, selected: Array[int], inside: bool) -> void:
	var offset: int=int(node.get("_offset",-1))
	if offset in roots:matches[offset]=int(matches.get(offset,0))+1
	var retain: bool=inside or offset in roots
	if retain and offset not in selected:selected.append(offset)
	for child: Dictionary in node.get("children",[]):_collect_offsets(child,roots,matches,selected,retain)

func open_menu() -> Dictionary:
	var hud: Object=_live_hud()
	if hud==null or not hud.has_signal("menu_pressed"):return _fail("source_main_menu_existing_menu_signal_missing")
	hud.emit_signal("menu_pressed")
	return {"ok":true,"emitted":true,"signal":"menu_pressed","action_result_known":false}

func open_quests() -> Dictionary:
	var hud: Object=_live_hud()
	if hud==null or not hud.has_method("open_quests"):return _fail("source_main_menu_existing_quest_method_missing")
	return _open_existing("open_quests")

func open_inventory() -> Dictionary:
	var hud: Object=_live_hud()
	if hud==null:return _fail("source_main_menu_hud_unavailable")
	# Existing World inventory_pressed connection owns its normal entry flow.
	hud.emit_signal("inventory_pressed")
	return {"ok":true,"emitted":true,"signal":"inventory_pressed","action_result_known":false}

func open_skills() -> Dictionary:
	return _open_existing("open_skills")

func open_shop() -> Dictionary:
	return _open_existing("open_shop")

func _open_existing(method: String) -> Dictionary:
	var hud: Object=_live_hud()
	if hud==null:return _fail("source_main_menu_hud_unavailable")
	hud.call(method)
	return {"ok":true,"dispatched":true,"method":method,"action_result_known":false}

func _live_hud() -> Object:
	return _hud.get_ref() if _hud!=null else null

static func _fail(code: String) -> Dictionary:
	return {"ok":false,"code":code}
