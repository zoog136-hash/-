extends "res://scripts/ui/original_ui/source_main_window_kit.gd"
## PVP 메시지 설정 (PVPBook_Popup_MessageOption) over the PVP북: the emoticon and
## message of a win, a loss and a 조롱, the effect of the win message and the
## switches. Everything is a draft until 확인; 취소 and the back key drop it.
## - The first checkbox covers win and loss, the second the 조롱.
## - A character is offered its own emoticons only (EmoticonTypeClassLink).
## - Btn_Close, a full-screen button behind the popup, takes no touch: one
##   beside a control must not throw a typed message away.
const ExtendedPack=preload("res://scripts/ui/original_ui/source_extended_scene_pack.gd")
const TouchRouter=preload("res://scripts/ui/original_ui/source_button_router.gd")
const SOURCE=preload("res://scripts/ai_users/pvp_message_source523.gd")
const SETTINGS=preload("res://scripts/ai_users/pvp_message_settings.gd")
const ROOT="UI/PVPBookScene.csb"
const MEMBER="UI/PVPBook/PVPBook_Popup_MessageOption.csb"
const SLOT="UI/PVPBook/Btn_EmoticonSelect.csb"
const MEMBERS: Array[String]=[ROOT,MEMBER,SLOT,"UI/Effect/Effect_Source/Fx_NeonSign.csb","UI/Effect/Effect_Source/Fx_Line.csb","UI/Effect/Effect_Source/Fx_SpotLight.csb"]
## Btn_EmoticonSelect Emoticon_Off/Icon_Dummy and Emoticon_On/Icon_Dummy.
const PICTURE_NODES: Array=[1672,608]
const P="PVPBook_Popup_MessageOption_Layout/Nd_Popup_MessageOption/"
## The end of PVPBookScene's clip Common_Popup_on: a popup is authored at 60 %
## and slightly small, and comes to its full look there.
const SHOWN_FRAME=155.0
const SLOTS=4
const PROMPT=[42104,"승리 또는 패배, 조롱 메세지를 입력해주세요."]
const EMPTY_FIELD="메시지를 남겨주세요."
const Z=160
var messages: RefCounted
var _book: WeakRef
var draft: Dictionary={}
var _choices: Array=[]
var _bound: Dictionary={}
var _touches: Node
var editors: Array[LineEdit]=[]

static func offered(pack: RefCounted) -> bool:
	return MEMBERS.all(func(member: String) -> bool:return pack.manifest.get("scenes",{}).has(member))

func required_members() -> Array[String]:
	return MEMBERS

func _root_member() -> String:
	return ROOT

## The scenes' records are only read here.
func _share_stage_records() -> bool:
	return true

func _root_position() -> Vector2:
	return Vector2.ZERO

func configure(pack: RefCounted, hud_node: Node) -> Dictionary:
	if not offered(pack):return _fail("source_window_member_missing")
	var own: RefCounted=ExtendedPack.over(pack,{})
	var external: Dictionary=own.manifest.get("externally_bound_texture_nodes",{}).duplicate()
	external[SLOT]=PICTURE_NODES
	own.manifest["externally_bound_texture_nodes"]=external
	return super.configure(own,hud_node)

func open(parent: Node, book: RefCounted, owner: RefCounted) -> Dictionary:
	_book=weakref(book)
	messages=owner
	draft=messages.settings()
	_choices=messages.player_choices()
	var opened: Dictionary=open_window(parent)
	if opened.get("ok",false):_scene.z_index=Z
	return opened

func close() -> void:
	if is_instance_valid(_touches):_touches.leave_field()
	super.close()
	editors.clear()
	_touches=null
	_bound={}
	var book: Object=_book.get_ref() if _book!=null else null
	if book!=null:book.cover_window()

func _spec() -> Dictionary:
	var spec: Dictionary={}
	for name: String in ["PVPBook_All_Layout","PVPBook_Popup_Ranking_Layout","PVPBook_Popup_OpponentInfo_Layout","PVPBook_Popup_MessageBox_Layout"]:spec[name]={"exclude":true}
	# Both dark layers of the original: the root's second one (it stands before
	# this popup) and the popup's own. A rule fits every path that ends with it,
	# so the root's first layer is hidden, not excluded.
	spec["Black_BG"]={"visible":false}
	spec["PVPBook_Popup_MessageOption_Layout/Black_BG"]={"visible":true}
	spec["PVPBook_Popup_MessageOption_Layout/Btn_Close"]={"touch_enabled":false}
	spec[P+"CheckBox"]={"selected":draft.pvp,"displaystate":true,"activate":_checked.bind("pvp")}
	spec[P+"CheckBox_0"]={"selected":draft.taunt,"displaystate":true,"activate":_checked.bind("taunt")}
	# The words beside a checkbox are its touch area too.
	spec[P+"Label_Title"]={"input":_label_input.bind("CheckBox")}
	spec[P+"Label_Title_0"]={"input":_label_input.bind("CheckBox_0")}
	for kind: int in range(3):
		var row: String=P+"Panel_Left/Panel_Set_%d/Emoticon_" % (kind+1)
		for slot: int in range(SLOTS):
			if slot>=_choices.size():
				spec[row+str(slot+1)]={"exclude":true}
				continue
			var chosen: bool=int(draft.em[kind])==int(_choices[slot].type)
			spec[row+"%d/Panel/Emoticon_On" % (slot+1)]={"visible":chosen}
			spec[row+"%d/Panel/Emoticon_Off" % (slot+1)]={"visible":not chosen,"activate":_emoticon.bind(kind,int(_choices[slot].type))}
		spec[P+"Panel_Center/Panel_Set_%d/Nd_Input/TextField" % (kind+1)]={"role":"source_text_field","editor":editors[kind] if kind<editors.size() else null}
	for effect: int in range(1,SETTINGS.EFFECTS.size()+1):
		spec[P+"Panel_Right/Btn_Effect%d_On" % effect]={"visible":int(draft.effect)==effect}
		spec[P+"Panel_Right/Btn_Effect%d_Off" % effect]={"visible":int(draft.effect)!=effect,"activate":_effect.bind(effect)}
	for pair: Array in [["Emoticon","emote"],["Message","text"]]:
		spec[P+"Panel_Bottom/Btn_%s_On" % pair[0]]={"visible":draft[pair[1]],"activate":_switch.bind(pair[1])}
		spec[P+"Panel_Bottom/Btn_%s_Off" % pair[0]]={"visible":not draft[pair[1]],"activate":_switch.bind(pair[1])}
	spec[P+"Panel_Disabled_All"]={"visible":not draft.pvp and not draft.taunt}
	spec[P+"Panel_Disabled_Pvp"]={"visible":not draft.pvp and draft.taunt}
	spec[P+"Panel_Disabled_Mockery"]={"visible":draft.pvp and not draft.taunt}
	# The dark plate of the 조롱 emoticons is authored hidden: it belongs to a
	# switched-off 조롱 while the win and loss rows stay in use.
	spec[P+"Panel_Disabled_Mockery/SlotBg_0_1"]={"visible":true}
	spec[P+"Btn_No"]={"activate":Callable(self,"_cancel")}
	spec[P+"Btn_Ok"]={"activate":Callable(self,"_accept")}
	return spec

func _build_stage() -> Dictionary:
	_touches=Touches.new()
	_touches.name="PvpMessageTouches"
	_touches.owner_window=weakref(self)
	editors.clear()
	for kind: int in range(3):
		var editor: LineEdit=preload("res://scripts/ui/native_touch_line_edit.gd").new()
		editor.name="PvpMessage%d" % (kind+1)
		editor.visible=false
		_touches.add_child(editor)
		editors.append(editor)
	_bound=_spec()
	var result: Dictionary=super._build_stage()
	if not result.get("ok",false):
		_touches.free()
		_touches=null
		editors.clear()
		return result
	_scene.add_child(_touches)
	for kind: int in range(3):_attach(kind)
	return result

func _attach(kind: int) -> void:
	var located: Dictionary=_locate(_scene,_out,P+"Panel_Center/Panel_Set_%d/Nd_Input/TextField" % (kind+1))
	if not located.get("ok",false):return
	var field: Node2D=located.player.source_nodes[located.offset].get_meta("source_text_field")
	if not field.attach_editor(false).get("ok",false):return
	var editor: LineEdit=editors[kind]
	editor.placeholder_text=EMPTY_FIELD
	editor.max_length=SOURCE.max_length()
	editor.text=_drawn(field._font,str(draft.msg[kind]))
	# The shared field empties the whole line for one character its font lacks;
	# here only that character goes.
	if editor.text_changed.is_connected(field._text_changed):editor.text_changed.disconnect(field._text_changed)
	editor.text_changed.connect(_typed.bind(editor))
	editor.focus_exited.connect(func() -> void:editor.text=_drawn(field._font,editor.text))
	editor.text_submitted.connect(func(_text: String) -> void:_touches.leave_field())

## `typing` keeps the single letters (U+1100 on, 천지인 ᆞ) a phone keyboard
## writes on the way to a syllable; they go when the field is left.
static func _drawn(font: Font, text: String, typing: bool=false) -> String:
	var kept: String=""
	for index: int in text.length():
		var code: int=text.unicode_at(index)
		if code==32 or font.has_char(code) or (typing and code>=0x1100 and code<0x1200):kept+=text[index]
	return kept

func _typed(text: String, editor: LineEdit) -> void:
	var font: Font=editor.get_theme_font("font")
	var kept: String=_drawn(font,text,true)
	if kept==text:return
	var caret: int=_drawn(font,text.left(editor.caret_column),true).length()
	editor.text=kept
	editor.caret_column=caret
	# The phone's keyboard keeps its own copy of the line.
	if editor.has_focus():editor._show_keyboard()

func _fill(root: Node2D, out: Dictionary) -> Dictionary:
	root.seek_frame(SHOWN_FRAME)
	for kind: int in range(3):
		for slot: int in range(mini(SLOTS,_choices.size())):
			var picture: Dictionary=SOURCE.picture(_choices[slot].files[0])
			for face: String in ["Off","On"]:
				var located: Dictionary=_locate(root,out,P+"Panel_Left/Panel_Set_%d/Emoticon_%d/Panel/Emoticon_%s/Icon_Dummy" % [kind+1,slot+1,face])
				if not located.get("ok",false) or not _show_picture(located.player,located.offset,picture):return _fail("source_pvp_emoticon_picture_missing")
	for index: int in range(SETTINGS.EFFECTS.size()):
		var name: String=SETTINGS.EFFECTS[index]
		var located: Dictionary=_locate(root,out,P+"Panel_Right/Panel_Effect_%d/%s_Layout" % [index+1,name])
		if located.get("ok",false):located.player.source_nodes[located.offset].get_meta("source_project_player").play(name+"_Loop",true)
	return {"ok":true,"emoticons":_choices.size()}

## --- Actions --------------------------------------------------------------------

func _write() -> Dictionary:
	var before: Dictionary=_bound
	_bound=_spec()
	return {"ok":_apply_changed_bindings(_scene,_out,before,_bound)}

func _label_input(event: InputEvent, box: String) -> void:
	if not event is InputEventScreenTouch or event.pressed or event.canceled:return
	var located: Dictionary=_locate(_scene,_out,P+box)
	if located.get("ok",false):located.player.source_nodes[located.offset].get_meta("source_checkbox")._toggle_and_dispatch()

func _checked(on: bool, field: String) -> Dictionary:
	draft[field]=on
	_touches.leave_field()
	return _write()

func _switch(field: String) -> Dictionary:
	if not draft.pvp and not draft.taunt:return _ignore()
	draft[field]=not draft[field]
	return _write()

func _emoticon(kind: int, type: int) -> Dictionary:
	if not bool(draft.taunt if kind==2 else draft.pvp):return _ignore()
	draft.em[kind]=type
	return _write()

func _effect(effect: int) -> Dictionary:
	if not draft.pvp:return _ignore()
	draft.effect=effect
	return _write()

func field_open(kind: int) -> bool:
	return bool(draft.taunt if kind==2 else draft.pvp)

func _cancel() -> Dictionary:
	close()
	return {"ok":true}

## With 메시지 출력 on, a side that is switched on needs its text: a win or a
## loss ("승리 또는 패배"), and the 조롱.
func _accept() -> Dictionary:
	for kind: int in range(3):draft.msg[kind]=SETTINGS.line(_drawn(editors[kind].get_theme_font("font"),editors[kind].text),SOURCE.max_length())
	if draft.text and ((draft.pvp and (str(draft.msg[0])+str(draft.msg[1])).is_empty()) or (draft.taunt and str(draft.msg[2]).is_empty())):
		_message(SOURCE.words(PROMPT[0],PROMPT[1]))
		return {"ok":true,"saved":false}
	messages.save_settings(draft)
	close()
	return {"ok":true,"saved":true}

## While a field has the keyboard focus the HUD's button router stands still,
## so the popup routes its own touches (as Common_Input_MessageBox does), and
## the popup moves up from under the phone's keyboard.
class Touches extends Node:
	var owner_window: WeakRef
	var _router=TouchRouter.new()
	var _shift: float=0.0

	func _ready() -> void:
		set_process(DisplayServer.has_feature(DisplayServer.FEATURE_VIRTUAL_KEYBOARD))

	func focused() -> int:
		var window: Object=owner_window.get_ref()
		if window==null:return -1
		for kind: int in window.editors.size():
			if is_instance_valid(window.editors[kind]) and window.editors[kind].has_focus():return kind
		return -1

	func leave_field() -> void:
		var kind: int=focused()
		if kind>=0:owner_window.get_ref().editors[kind].release_focus()

	func _input(event: InputEvent) -> void:
		var window: Object=owner_window.get_ref()
		if window==null or not window.is_open() or not (event is InputEventScreenTouch or event is InputEventScreenDrag):return
		for kind: int in window.editors.size():window.editors[kind].editable=window.field_open(kind)
		if focused()>=0:
			if event is InputEventScreenTouch and event.pressed and not event.canceled and not _on_field(window,event.position):leave_field()
		elif not _router.is_capturing():return
		var buttons: Array=[]
		_collect(window._scene,buttons)
		if _router.route(event,event.position,buttons).get("handled",false):get_viewport().set_input_as_handled()

	static func _on_field(window: Object, at: Vector2) -> bool:
		for editor: LineEdit in window.editors:
			if Rect2(Vector2.ZERO,editor.size).has_point(editor.get_global_transform_with_canvas().affine_inverse()*at):return true
		return false

	static func _collect(node: Node, found: Array) -> void:
		if (node is CanvasItem and not node.is_visible_in_tree()) or node.is_queued_for_deletion():return
		var children: Array[Node]=node.get_children()
		children.reverse()
		for child: Node in children:_collect(child,found)
		for meta: String in ["source_button","source_checkbox"]:
			if node.has_meta(meta):found.append(node.get_meta(meta))

	## The field in use stands in the middle of what the keyboard leaves free.
	func _process(_delta: float) -> void:
		var window: Object=owner_window.get_ref()
		if window==null or not window.is_open():return
		var wanted: float=0.0
		var kind: int=focused()
		var keyboard: float=float(DisplayServer.virtual_keyboard_get_height())/maxf(1.0,DisplayServer.window_get_size().y)
		if kind>=0 and keyboard>0.0:
			var screen: float=window._scene.get_viewport_rect().size.y
			var editor: LineEdit=window.editors[kind]
			var to_design: float=1.0/maxf(0.01,window._scene.get_global_transform_with_canvas().get_scale().y)
			var middle: float=(editor.get_global_transform_with_canvas()*(editor.size*0.5)).y-_shift/to_design
			wanted=minf(0.0,(screen*(1.0-keyboard)*0.5-middle)*to_design)
		if is_equal_approx(wanted,_shift):return
		_shift=wanted
		window._scene.position.y=_shift
