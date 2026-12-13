extends "res://scripts/ui/original_ui/source_main_window_kit.gd"
## The installer also carries these decoded 523 records in the icon index.
## Limit reads and authenticate each before the UI52 renderer sees it.
const PAGE="UI/FloatingUi/CharacterInfo_NickName_Page_B.csb"
const ROW="UI/FloatingUi/CharacterInfo_List_NickName_Personal.csb"
const FORM="UI/FloatingUi/CharacterInfo_NickName_Setting.csb"
const RECORDS={
	PAGE:[88706988,18326,"add5b62fdf5565fa1884705337156cb278ca9f876ac7ef6dd32bf95ec4574cd6"],
	ROW:[88541342,41449,"3ba905fa8261312e93b367fa75c551343128532341c475a99ae20aa8f7c0d06b"],
	FORM:[88725366,173466,"8c29f5f2448c6e18d0c2886cc62e1bbd25e860732d7e256ffe7b498835e1dc1d"]}
const FILTERS=["Gray","White","Green","Blue","Red","Purple","Yellow","Mint"]
const COLOR_IDS=[2,12,22,32,42,52,62,72]
var _owner: WeakRef
var _revision: int
var _slot: int
var _color: int
var editor: LineEdit
var popup: Node2D
var _field: Node
var row_scenes: Array=[]
var _popup_out: Dictionary={}
var _colors: Array=[]
var _pending: Dictionary={}

func setup(pack:RefCounted,owner:RefCounted,host:Node)->bool:
	var selected:=OS.get_environment("TWILIGHT_SOURCE523_UI_ICONS")
	if selected.is_empty():return false
	var file:=FileAccess.open(selected.get_base_dir().path_join("complete_pack/original_ui.json"),FileAccess.READ)
	if file==null:return false
	var records:Dictionary={}
	for member:String in RECORDS:
		var span:Array=RECORDS[member]
		if file.get_length()<span[0]+span[1]:return false
		file.seek(span[0])
		var raw:=file.get_buffer(span[1])
		var sha:=HashingContext.new()
		sha.start(HashingContext.HASH_SHA256)
		sha.update(raw)
		if sha.finish().hex_encode()!=span[2]:return false
		var record:Variant=JSON.parse_string(raw.get_string_from_utf8())
		if not record is Dictionary or not record.get("nodeTree") is Dictionary:return false
		records["scene|"+str(pack.get_instance_id())+"|"+member]=record
	_pack=pack
	_stage_trees=records
	_owner=weakref(owner)
	_hud=weakref(host)
	return true

func _scene_of(member:String,spec:Dictionary,out:Dictionary,list_key:String="")->Dictionary:
	var bound:=_bind(member,"",[],spec,out,list_key)
	var scene:=Scene.new()
	var built:Dictionary=scene.configure_nodes(_pack,member,bound.scope,bound.bindings,"",_stage_trees)
	if not built.ok:
		scene.free()
		return built
	return {"ok":true,"scene":scene}

func mount(page:Node2D,titles:Object)->bool:
	var locked:bool=not titles.personal.unlocked(titles.state)
	_revision=int(titles.state.revision)
	var expected: Dictionary={}
	for row:Dictionary in titles.source.personal.get("colors",[]):expected[int(row.id)]=row
	_colors=[]
	for id:int in COLOR_IDS:
		if not expected.has(id):return false
		_colors.append(expected[id])
	if int(titles.source.personal.get("max_names",0))!=5:return false
	_out={}
	var result:=_scene_of(PAGE,{"Nd_Content":{"visible":not locked},"Nd_Lock":{"visible":locked}},_out)
	if not result.ok:
		last_result=result
		return false
	_scene=result.scene
	row_scenes=[]
	if not locked:
		var state:Dictionary=titles.personal.data(titles.state)
		var rows:Array=[]
		for i:int in int(titles.source.personal.max_names):
			var used:bool=i<state.names.size()
			var empty:bool=i==state.names.size()
			rows.append({"member":ROW,"spec":{
				"Text_Info":{"visible":not used},"Text_Nick":{"role":"source_text","visible":used,"text":str(state.names[i]) if used else ""},
				"Text_Apply":{"visible":used and titles.state.display and int(state.active)==i},
				"Btn_Normal":{"activate":_apply_slot.bind(i),"displaystate":used},
				"Btn_Reset":{"activate":_remove_slot.bind(i),"visible":used},
				"Btn_Set":{"activate":_edit_slot.bind(i),"visible":used or empty}}})
		var made:=_fill_list(_scene,_out,"ListView",rows)
		if not made.ok:
			last_result=made
			_scene.free()
			_scene=null
			return false
		row_scenes=made.scenes
		for row:Node2D in row_scenes:
			for node:Node in row.source_nodes.values():
				if node.has_meta("source_button"):node.get_meta("source_button").set_meta(Router.DRAG_META,_owner.get_ref()._nick_input)
	page.add_child(_scene)
	return true

func _apply_slot(index:int)->Dictionary:
	var t=world().titles
	var p=t.personal.data(t.state)
	if index>=p.names.size() or _revision!=int(t.state.revision):return {"ok":false}
	if _pending.get("name","")==p.names[index] and _pending.get("revision")==_revision:
		var applied:Dictionary=t.personal.activate(index,_pending.color,_revision)
		if applied.ok:_pending={}
		return _finish(applied)
	return _owner.get_ref()._nick_row_tapped(index)

func _finish(outcome:Dictionary)->Dictionary:
	if is_instance_valid(hud()) and not str(outcome.get("message","")).is_empty():hud().show_message(outcome.message)
	if outcome.ok and _owner.get_ref()!=null:_owner.get_ref().refresh()
	return outcome

func _remove_slot(index:int)->Dictionary:
	var t=world().titles
	var p=t.personal.data(t.state)
	if index>=p.names.size() or _revision!=int(t.state.revision):return {"ok":false}
	var rev:=_revision
	var accepted:=func(_n:int)->void:
		if is_open() and _revision==rev:_finish(t.personal.remove(index,rev))
	var review=hud().confirm_source_action("개인 호칭 삭제",str(p.names[index])+" 호칭을 삭제하시겠습니까?","삭제",accepted,true)
	return {"ok":is_instance_valid(review)}

func _edit_slot(index:int)->Dictionary:
	if is_instance_valid(popup):return {"ok":false}
	var t=world().titles
	var p=t.personal.data(t.state)
	if index>p.names.size() or _revision!=int(t.state.revision):return {"ok":false}
	var unlocked:Array=t.personal.colors(t.state)
	if unlocked.is_empty():return {"ok":false}
	_slot=index
	_color=int(p.color_rule) if p.active==index else int(unlocked[0].id)
	if index<p.names.size() and _pending.get("revision")==_revision and _pending.get("name")==p.names[index]:_color=_pending.color
	editor=preload("res://scripts/ui/native_touch_line_edit.gd").new()
	editor.visible=false
	editor.text=str(p.names[index]) if index<p.names.size() else ""
	_scene.add_child(editor)
	var spec:Dictionary={"Fx_Popup_LeftUp":{"exclude":true},"Fx_Popup_RightBottom":{"exclude":true},
		"TextField":{"role":"source_text_field","editor":editor},
		"Btn_Cancel":{"activate":_dismiss_form},"Btn_Confirm":{"activate":_store}}
	for i:int in FILTERS.size():
		var prefix:String="Btn_Filter_"+FILTERS[i]+"/"
		var color:Dictionary=_colors[i]
		var allowed:bool=t.personal.owned(t.state,int(color.stage))
		spec[prefix+"Btn_Lock"]={"visible":not allowed}
		for face:String in ["Btn_On","Btn_Off"]:
			spec[prefix+face]={"visible":allowed and (face=="Btn_On")==(_color==int(color.id)),"activate":_choose_color.bind(i)}
	_popup_out={}
	var built:=_scene_of(FORM,spec,_popup_out)
	if not built.ok:
		_dismiss_form()
		return built
	popup=built.scene
	var origin:Node2D=_owner.get_ref()._parent.get_ref()
	origin.add_child(popup)
	popup.z_index=210
	popup.position=_root_position()-Vector2(0,_node_size(_popup_out,"Bg/Bg").y/2)
	var field:=_locate(popup,_popup_out,"TextField")
	if field.ok:
		var target:Node=field.player.source_nodes.get(field.offset)
		if is_instance_valid(target) and target.has_meta("source_text_field"):
			_field=target.get_meta("source_text_field")
	if not is_instance_valid(_field) or not _field.attach_editor().get("ok",false):
		_dismiss_form()
		return {"ok":false}
	editor.max_length=16
	_preview()
	return {"ok":true}

func _preview()->void:
	for row:Dictionary in _colors:
		if int(row.id)==_color:editor.add_theme_color_override("font_color",Color("#"+str(row.hex)))

func _choose_color(index:int)->Dictionary:
	var t=world().titles
	if not t.personal.owned(t.state,int(_colors[index].stage)):return {"ok":false}
	_color=int(_colors[index].id)
	for i:int in FILTERS.size():
		if not t.personal.owned(t.state,int(_colors[i].stage)):continue
		for face:String in ["Btn_On","Btn_Off"]:
			var at:=_locate(popup,_popup_out,"Btn_Filter_"+FILTERS[i]+"/"+face)
			if at.ok:at.player.source_nodes[at.offset].visible=(face=="Btn_On")==(i==index)
	_preview()
	return {"ok":true}

func _store()->Dictionary:
	if not is_instance_valid(editor) or not is_instance_valid(popup):return {"ok":false}
	var t=world().titles
	var value:=editor.text
	var chosen:=_color
	if _slot<int(t.personal.data(t.state).names.size()) and t.personal.data(t.state).names[_slot]==value:
		_pending={"name":value,"color":chosen,"revision":_revision}
		return _dismiss_form()
	var result:Dictionary=t.personal.edit(_slot,value,_revision)
	if result.ok:
		# Saving and selecting a name remain two different user actions.
		_pending={"name":value,"color":chosen,"revision":int(t.state.revision)}
		_dismiss_form()
	return _finish(result)

func _dismiss_form()->Dictionary:
	if is_instance_valid(_field):_field.release_editor()
	_field=null
	if is_instance_valid(editor):editor.queue_free()
	editor=null
	if is_instance_valid(popup):
		popup.hide()
		popup.queue_free()
	popup=null
	return {"ok":true}

func close()->void:
	_dismiss_form()
	row_scenes=[]
	super.close()
