extends Control
## The original text input box Common_Input_MessageBox: a title, one line of
## text, 취소 / 확인. Its record is read from the installed complete manifest;
## without it open() is false and the caller keeps its own page.
## The node name puts the box behind the HUD's usual modal guards. While its
## editor has the keyboard focus the HUD's button router stands still, so the
## box routes its own touches.
const Kit=preload("res://scripts/ui/original_ui/source_main_window_kit.gd")
const ExtendedPack=preload("res://scripts/ui/original_ui/source_extended_scene_pack.gd")
const Router=preload("res://scripts/ui/original_ui/source_button_router.gd")
const MEMBER="UI/CommonUi/Common_Input_MessageBox.csb"
const SPANS={MEMBER:[30323603,36790,"f851b4736fac68385d6b72d7e910c564a1b0e22d2f4077752b4a6435b94136ba"]}
const FIELD=6780
var editor: LineEdit
var _scene: Node2D
var _field: Node2D
var _buttons: Array=[]
var _router=Router.new()
var _accept: Callable
var _design: Vector2
var _height: float
var _keyboard: float=0.0

## Opens over `hud`'s Root; 확인 closes the box and calls accept(text).
static func open(hud: Node, title: String, text: String, limit: int, accept: Callable) -> Control:
	var root: Node=hud.get_node_or_null("Root")
	var controller: Variant=hud.get("original_main_ui_controller")
	if root==null or root.has_node("TwilightConfirmation") or not is_instance_valid(controller):return null
	var box: Control=load("res://scripts/ui/original_ui/source_main_name_input.gd").new()
	root.add_child(box)
	if box._build(controller._pack,controller._design_size,title,text,limit,accept):return box
	box.queue_free()
	return null

## The open UI pack with this box's record, kept for the next opening.
static var _kept: RefCounted
static var _kept_for: int=0

static func _records(pack: RefCounted) -> RefCounted:
	if pack==null or _kept_for==pack.get_instance_id():return _kept
	_kept_for=pack.get_instance_id()
	_kept=ExtendedPack.over(pack,SPANS)
	if _kept!=null:
		# The field's client callback has no part here: the box reads its editor.
		var widget: Dictionary=Kit.Scene._node_at_offset(_kept._extra[MEMBER].nodeTree,FIELD).options.widgetOptions
		widget.callBackType=""
		widget.callBackName=""
	return _kept

func _build(pack: RefCounted, design: Vector2, title: String, text: String, limit: int, accept: Callable) -> bool:
	var records: RefCounted=_records(pack)
	if records==null or minf(design.x,design.y)<=0.0:return false
	editor=preload("res://scripts/ui/native_touch_line_edit.gd").new()
	editor.text=text
	editor.visible=false
	add_child(editor)
	var kit:=Kit.new()
	kit._pack=records
	var out: Dictionary={}
	var built: Dictionary=kit._scene_of(MEMBER,{
		"Bg/Text_Title":{"role":"source_text","text":title},
		"Bg/TextField":{"role":"source_text_field","editor":editor},
		"Btn_Cancel":{"activate":_cancel},"Btn_Yes":{"activate":_confirm},
		"Fx_Popup_LeftUp":{"exclude":true},"Fx_Popup_RightBottom":{"exclude":true}},out)
	if not built.get("ok",false):return false
	_scene=built.scene
	add_child(_scene)
	for name: String in ["Btn_Cancel","Btn_Yes"]:
		var at: Dictionary=Kit._locate(_scene,out,name)
		if not at.get("ok",false):return false
		_buttons.append(at.player.source_nodes[at.offset].get_meta("source_button"))
	var field: Dictionary=Kit._locate(_scene,out,"Bg/TextField")
	if not field.get("ok",false):return false
	_field=field.player.source_nodes[field.offset].get_meta("source_text_field")
	if not _field.attach_editor(false).get("ok",false):return false
	editor.max_length=limit
	editor.text_submitted.connect(func(_text: String) -> void:_confirm())
	_accept=accept
	_design=design
	_height=kit._node_size(out,"Bg/Bg").y
	name="TwilightConfirmation"
	z_index=400
	mouse_filter=Control.MOUSE_FILTER_STOP
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	resized.connect(_fit)
	_fit()
	return true

func _fit() -> void:
	var factor: float=minf(size.x/_design.x,size.y/_design.y)
	_scene.scale=Vector2.ONE*factor
	_scene.position=Vector2(size.x*0.5,top_for(size.y,_height*factor,_keyboard))

## The box's top: the middle of what the phone's keyboard leaves of the screen.
static func top_for(screen: float, box: float, keyboard: float) -> float:
	return maxf(0.0,(screen-keyboard-box)*0.5)

func _process(_delta: float) -> void:
	if not DisplayServer.has_feature(DisplayServer.FEATURE_VIRTUAL_KEYBOARD):return
	var covered: float=DisplayServer.virtual_keyboard_get_height()*size.y/maxf(1.0,DisplayServer.window_get_size().y)
	if is_equal_approx(covered,_keyboard):return
	_keyboard=covered
	_fit()

func dismiss() -> void:
	_accept=Callable()
	_router.cancel()
	hide()
	name="CompletedConfirmation"
	queue_free()

func _cancel() -> Dictionary:
	dismiss()
	return {"ok":true}

func _confirm() -> Dictionary:
	var accept: Callable=_accept
	var text: String=editor.text
	dismiss()
	if accept.is_valid():accept.call(text)
	return {"ok":true}

func _input(event: InputEvent) -> void:
	if not is_visible_in_tree():return
	if event is InputEventScreenTouch or event is InputEventScreenDrag:
		if _router.route(event,event.position,_buttons).get("handled",false):get_viewport().set_input_as_handled()
	elif event is InputEventKey and event.pressed and event.keycode==KEY_ESCAPE:
		dismiss()
		get_viewport().set_input_as_handled()
