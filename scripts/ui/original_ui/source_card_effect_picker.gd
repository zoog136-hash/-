extends "res://scripts/ui/original_ui/source_main_window_kit.gd"
## Change_CollectionView's own ItemBook_Tab_Filter project. Keep the staged
## selection separate from the applied collection filter and from ItemBook.
const Search=preload("res://scripts/ui/original_ui/source_main_inventory_search.gd")
const FILTER="UI/ItemBook/ItemBook_Tab_Filter.csb"
const FILTER_SHA="4570bc25481b9208e9641529ea99e1e44adc1b48d6dd203e4f20567f324ca24a"
const PROJECT=568
const LIST="card_effects"
const PREF="card_collection_filters523"
var choices: Dictionary={}
var draft: Dictionary={}
var group: String
var apply: Callable

func _root_member() -> String:
	return FILTER

static func supports(pack: RefCounted) -> bool:
	if pack==null:return false
	var files: Dictionary=pack.manifest.get("files",{})
	return files.get(Search.CARD_COLLECTION,{}).get("sha256")==Search.CARD_COLLECTION_SHA \
		and files.get(FILTER,{}).get("sha256")==FILTER_SHA \
		and pack.manifest.get("scenes",{}).has(FILTER)

func open(host: Node2D, category: String, labels: Dictionary, selected: Array[String], done: Callable) -> Dictionary:
	choices=labels
	group=category
	apply=done
	draft.clear()
	for id: String in labels:
		if selected.is_empty() or id in selected:draft[id]=true
	var spec: Dictionary={"Btn_Close":{"activate":_discard},
		"Nd_All/Btn_On":{"activate":_all},"Nd_All/Btn_Off":{"activate":_all},
		"Nd_All/Btn_On/Fx_CheckBox":{"exclude":true},
		"Btn_Apply":{"activate":_confirm},"Btn_Save":{"activate":_save},
		"Btn_Back":{"activate":_load_saved},"ListView":{"input":_list_input.bind(LIST)}}
	var bound: Dictionary=_bind(FILTER,"",[],spec,_out)
	bound.bindings[212]={"visible":true}
	var panel:=Scene.new()
	var result: Dictionary=panel.configure_project(_pack,Search.CARD_COLLECTION,PROJECT,bound.bindings,bound.scope)
	if result.get("ok",false):result=panel.activate_authored_component_opacity()
	if result.get("ok",false):
		result=_virtual_list(panel,_out,"ListView",labels.keys(),Vector2(176,48),_choice,3,LIST)
	if not result.get("ok",false):
		panel.free()
		return result
	_scene=panel
	panel.z_index=1
	host.add_child(panel)
	return _refresh_checks()

func _choice(id: String, key: String) -> Dictionary:
	var spec: Dictionary={}
	var action: Callable=_toggle.bind(id)
	for state: String in ["On","Off"]:
		var path: String="Nd_All/Btn_"+state
		spec[path]={"visible":draft.has(id)==(state=="On"),"activate":action}
		spec[path+"/Label"]={"role":"source_text","text":choices[id]}
	spec["Nd_All/Btn_On/Fx_CheckBox"]={"exclude":true}
	spec["Nd_All/Btn_On/Img_Light"]={"exclude":true}
	var out: Dictionary={}
	var bound: Dictionary=_bind(FILTER,"",[],spec,out,key)
	var scope: Array[int]=[]
	var tree: Dictionary=_read_stage_tree(FILTER)
	for offset: int in [6780,9392]:_collect_subtree(Scene._node_at_offset(tree,offset),scope)
	var included: Array[int]=[]
	for offset: int in scope:
		if offset in bound.scope:included.append(offset)
	var row:=Scene.new()
	var configured: Dictionary=row.configure_nodes(_pack,FILTER,included,bound.bindings)
	if not configured.get("ok",false):
		row.free()
		return configured
	row.set_meta("effect_id",id)
	var area: Control=row.source_nodes[9392].get_meta("source_button").get("_input_area")
	return {"ok":true,"scene":row,"origin":Vector2(area.global_position.x,-area.global_position.y-area.size.y)}

func _refresh_checks() -> Dictionary:
	var all: bool=draft.size()==choices.size()
	_scene.source_nodes[6780].visible=all
	_scene.source_nodes[9392].visible=not all
	_scene.source_nodes[284].get_meta("source_button").set_source_state("disabled" if draft.is_empty() else "normal")
	_scene.source_nodes[952].visible=not draft.is_empty()
	_scene.source_nodes[336].visible=draft.is_empty()
	for row: Node2D in _scrolls[LIST].mounted.values():
		var on: bool=draft.has(row.get_meta("effect_id"))
		row.source_nodes[6780].visible=on
		row.source_nodes[9392].visible=not on
	return {"ok":true}

func _toggle(id: String) -> Dictionary:
	if _dragged():return {"ok":true}
	if draft.has(id):draft.erase(id)
	else:draft[id]=true
	return _refresh_checks()

func _all() -> Dictionary:
	if draft.size()==choices.size():draft.clear()
	else:
		for id: String in choices:draft[id]=true
	return _refresh_checks()

func _confirm() -> Dictionary:
	if draft.is_empty() or not apply.is_valid():return {"ok":false}
	var selected: Array[String]=[]
	if draft.size()!=choices.size():selected.assign(draft.keys())
	var callback:=apply
	close()
	return callback.call(selected)

func _discard() -> Dictionary:
	close()
	return {"ok":true}

func _save() -> Dictionary:
	var owner: Object=world()
	if owner==null or draft.is_empty():return {"ok":false}
	var stored: Variant=owner.ui_preferences.get(PREF,{})
	if not stored is Dictionary:stored={}
	stored[group]=draft.keys()
	owner.ui_preferences[PREF]=stored
	owner._request_deferred_save()
	return {"ok":true}

func _load_saved() -> Dictionary:
	var owner: Object=world()
	if owner==null:return {"ok":false}
	var stored: Variant=owner.ui_preferences.get(PREF,{})
	var saved: Variant=stored.get(group) if stored is Dictionary else null
	var valid: Dictionary={}
	if saved is Array:
		for id: Variant in saved:
			if id is String and choices.has(id):valid[id]=true
	if valid.is_empty():return {"ok":false}
	draft=valid
	return _refresh_checks()
