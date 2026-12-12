extends RefCounted
## Read-only attack and AC. UI52 mounts the MD and AC branches only.
## Hud_CharInfo Sp_Icon_RD (17828) and Text_RD (17876) have exactly the
## MD pair's size, transform, blend, font, anchor and outline. Bind the RD
## frame from the same verified atlas without activating more scene nodes.
const MEMBER="UI/Main/Hud_CharInfo.csb"
const SHA256="9532ebdf565004332c1a566ee9f7fbf839aaa580b2db3600a187633820c7d805"
const SOURCE_OFFSETS: Array[int]=[18508,18556,15324,15372]
const MD_ICON=18508
const MD_TEXT=18556
const RD_ICON=17828
const RD_TEXT=17876
const RD_FRAME={"path":"Hud_Cha_Icn_RD.png","plistFile":"UI_Resource/Atlas_Hud.plist","resourceType":1}
const AC_TEXT=15372
const ATTACK_BUTTON=16680
const DEFENSE_BUTTON=12856

static func snapshot(hud: Object) -> Dictionary:
	if not is_instance_valid(hud):return _fail("source_primary_stats_existing_hud_required")
	var state: Variant=hud.get("character_state")
	if not state is Dictionary:return _fail("source_primary_stats_owner_state_missing")
	var ranged: bool=state.get("weapon_attack_kind")=="ranged"
	var damage_key: String="ranged_damage" if ranged else "melee_damage"
	for key: String in [damage_key,"ac"]:
		if typeof(state.get(key))!=TYPE_INT:return {"ok":false,"code":"source_primary_stats_actual_integer_required","field":key,"presentation_requires_hide":true}
	return {"ok":true,"ranged":ranged,"attack_text":str(state[damage_key]),"ac":state.ac}

static func build(pack: RefCounted, hud: Object) -> Dictionary:
	var source: Dictionary=_active_source(pack)
	if not source.get("ok",false):return source
	var values: Dictionary=snapshot(hud)
	if not values.get("ok",false):return values
	var bindings: Dictionary={
		MD_ICON:{"visible":true},
		MD_TEXT:{"role":"source_text","text":values.attack_text},
		AC_TEXT:{"role":"source_text","text":str(values.ac)},
		ATTACK_BUTTON:{"role":"button","displaystate":false,"activate":Callable()},
		DEFENSE_BUTTON:{"role":"button","displaystate":false,"activate":Callable()}
	}
	var offsets: Array[int]=SOURCE_OFFSETS.duplicate()
	if source.ranged_pair:
		offsets.append_array([RD_ICON,RD_TEXT])
		bindings[RD_ICON]={"visible":values.ranged}
		bindings[RD_TEXT]={"role":"source_text","text":values.attack_text}
		bindings[MD_ICON].visible=not values.ranged
	return {"ok":true,"member":MEMBER,"sha256":SHA256,"source_node_offsets":offsets,"bindings":bindings,"values":values,"value_basis":"weapon_attack_kind and corresponding damage/ac integers","partial_source_scene":true,"complete_screen_contract":false,"read_only":true,"button_actions_connected":false,"unconnected_controls":[{"offset":ATTACK_BUTTON,"field":"original_attack_button_action_and_mode_selection"},{"offset":DEFENSE_BUTTON,"field":"original_defense_button_action_and_mode_selection"}],"unresolved_fields":["original_RD_SP_MR_DR_PDR_selection_contracts"]}

## Preserve the sprite material and never hide the shared text ancestor.
## Older partial packs without the exact frame still show the number alone.
static func set_attack_icon(scene: Node2D, ranged: bool) -> Dictionary:
	if scene.source_nodes.has(RD_ICON) and scene.source_nodes.has(RD_TEXT):
		var toggle: Dictionary=scene.set_bound_visible(MD_ICON,not ranged)
		if not toggle.get("ok",false):return toggle
		return scene.set_bound_visible(RD_ICON,ranged)
	var container: Node = scene.source_nodes.get(MD_ICON)
	if not is_instance_valid(container) or not container.has_meta("source_sprite"):
		return _fail("source_primary_stats_melee_sprite_required")
	var pixels: Sprite2D = container.get_meta("source_sprite")
	if not is_instance_valid(pixels):return _fail("source_primary_stats_melee_sprite_required")
	if not pixels.has_meta("melee_frame") and pixels.texture!=null:
		pixels.set_meta("melee_frame",pixels.texture)
	if ranged:
		var frame: Texture2D=scene.source_pack.texture(RD_FRAME,true) if scene.source_pack.has_method("texture") else null
		pixels.visible=frame!=null and frame.get_size()==Vector2(38,38)
		if pixels.visible:pixels.texture=frame
	else:
		if pixels.has_meta("melee_frame"):pixels.texture=pixels.get_meta("melee_frame")
		pixels.visible=true
	return {"ok":true}

## The complete admitted scope was already checked by build and mount.
## Touch only changed bindings on that mounted scene, without reading the tree.
static func refresh(scene: Node2D, values: Dictionary, previous: Dictionary) -> Dictionary:
	if not is_instance_valid(scene) or scene.get("source_member")!=MEMBER or not scene.has_method("set_bound_text"):return _fail("source_primary_stats_original_scene_required")
	var pack: Variant=scene.get("source_pack")
	if not pack is RefCounted:return _fail("source_primary_stats_original_pack_required")
	if pack.manifest.get("files",{}).get(MEMBER,{}).get("sha256","")!=SHA256:return _fail("source_primary_stats_original_identity_mismatch")
	if previous.get("ranged")!=values.ranged:
		var icon: Dictionary=set_attack_icon(scene,values.ranged)
		if not icon.get("ok",false):return icon
	var pair: bool=scene.source_nodes.has(RD_TEXT)
	if previous.get("attack_text")!=values.attack_text or (pair and previous.get("ranged")!=values.ranged):
		var result: Dictionary=scene.set_bound_text(RD_TEXT if pair and values.ranged else MD_TEXT,values.attack_text)
		if not result.get("ok",false):return result
	if previous.get("ac")!=values.ac:
		var result: Dictionary=scene.set_bound_text(AC_TEXT,str(values.ac))
		if not result.get("ok",false):return result
	return {"ok":true,"values":values,"read_only":true,"button_actions_connected":false,"partial_source_scene":true,"complete_screen_contract":false,"game_state_written":false}

static func _active_source(pack: RefCounted) -> Dictionary:
	if pack==null or pack.manifest.get("files",{}).get(MEMBER,{}).get("sha256","")!=SHA256:return _fail("source_primary_stats_original_identity_mismatch")
	# scene() is the activated permitted scope. A full layout_source record
	# does not authorize widening the existing smaller v6 runtime scene.
	var tree: Dictionary=pack.scene(MEMBER)
	var missing: Array[int]=[]
	for offset: int in SOURCE_OFFSETS:
		if _find(tree.get("nodeTree",{}),offset).is_empty():missing.append(offset)
	if not missing.is_empty():return {"ok":false,"code":"source_primary_stats_nodes_not_in_active_pack_scope","missing_source_offsets":missing,"presentation_requires_hide":true}
	var rd: Dictionary=_find(tree.nodeTree,RD_ICON)
	return {"ok":true,"ranged_pair":not _find(rd,RD_TEXT).is_empty()}

static func _find(node: Dictionary, offset: int) -> Dictionary:
	if node.get("_offset")==offset:return node
	for child: Dictionary in node.get("children",[]):
		var found: Dictionary=_find(child,offset)
		if not found.is_empty():return found
	return {}

static func _fail(code: String) -> Dictionary:
	return {"ok":false,"code":code,"presentation_requires_hide":true}
