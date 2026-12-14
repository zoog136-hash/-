extends Control
## Original Shop purchase success, for a single delivered ItemClass stack.
## The 75x75 authored list has one slot. Never show a sample picture or
## represent a bundle by one member. Draws and pending orders own their UI.
const Scene=preload("res://scripts/ui/original_ui/sprite_scene.gd")
const Slots=preload("res://scripts/ui/original_ui/source_main_inventory_slots.gd")
const Images=preload("res://scripts/ui/source523_image_assets.gd")
const Native=preload("res://scripts/ui/original_ui/source_native_icon_scenes.gd")
const Pack=preload("res://scripts/ui/original_ui/source_pack.gd")
const MEMBER="UI/CommonUi/Common_SlotPopup.csb"
const OFFSET=32390121
const LENGTH=123351
const DIGEST="9d135c370f11f3a5292df013cc8a9eca0bf3d1cdcb59c73ba42e8a1ca207b27b"
const CLOSE=7828
const TITLE=3828
const MESSAGE=3448
const LIST=2884
const SCOPE: Array[int]=[CLOSE,1440,3360,6968,6580,6208,5832,5452,5068,4684,4288,TITLE,MESSAGE,LIST]
var _scene: Node2D
var _slot: Node2D
var _design: Vector2

static func token_for(order: Dictionary) -> Dictionary:
	if order.get("status")!="claimed" or order.get("kind")!="market":return {}
	var goods: Array=order.get("goods",[])
	if goods.size()!=1 or int(goods[0].get("unit_id",0))!=4:return {}
	if int(goods[0].get("class_id",0))<=0 or int(goods[0].get("amount",0))<=0:return {}
	return goods[0]

static func record(path: String) -> Dictionary:
	var f:=FileAccess.open(path,FileAccess.READ)
	if f==null or f.get_length()<OFFSET+LENGTH:return {}
	f.seek(OFFSET)
	var bytes:=f.get_buffer(LENGTH)
	if bytes.size()!=LENGTH or Pack._sha256(bytes)!=DIGEST:return {}
	return JSON.parse_string(bytes.get_string_from_utf8())

func configure(hud: Node, pack: RefCounted, order: Dictionary, cache: Dictionary) -> bool:
	var token:=token_for(order)
	var icons:=OS.get_environment("TWILIGHT_SOURCE523_UI_ICONS")
	var title:=str(order.get("display_name","")).strip_edges()
	if token.is_empty() or icons.is_empty() or title.is_empty():return false
	var controller: Variant=hud.get("original_main_ui_controller")
	if not is_instance_valid(controller):return false
	_design=controller._design_size
	if minf(_design.x,_design.y)<=0:return false
	if not cache.has(icons):
		var data:=record(icons.get_base_dir().path_join("complete_pack/original_ui.json"))
		if data.is_empty():return false
		cache[icons]=data
	var reads: Dictionary={}
	reads["scene|"+str(pack.get_instance_id())+"|"+MEMBER]=cache[icons]
	var bindings: Dictionary={
		CLOSE:{"role":"button","activate":Callable(self,"_close")},
		TITLE:{"role":"source_text","text":"\"%s\" 구매 성공"%title},
		MESSAGE:{"role":"static_source_text"},
		LIST:{"role":"source_list","row_offsets":[],"input":Callable(self,"_ignore")}}
	_scene=Scene.new()
	add_child(_scene)
	if not _scene.configure_nodes(pack,MEMBER,SCOPE,bindings,"",reads).ok:return false
	if not _scene.source_nodes[CLOSE].has_meta("source_button"):return false
	var list: Node=_scene.source_nodes[LIST]
	# A single delivered stack never scrolls. Let the original full-screen
	# close button receive a tap on the icon as well as the surrounding art.
	var capture:=list.find_child("OriginalSourceInput",true,false) as Control
	if capture!=null:capture.mouse_filter=Control.MOUSE_FILTER_IGNORE
	var content: Node2D=list.get_meta("source_list_content")
	if not is_instance_valid(content):return false
	var scope: Array[int]=[Slots.BACKGROUND,Slots.ICON,Slots.AMOUNT]
	var fields: Dictionary={
		Slots.ICON:{"role":"source_asset_slot","visible":false},
		Slots.AMOUNT:{"role":"source_text","text":str(int(token.amount)),"visible":true}}
	_slot=Scene.new()
	content.add_child(_slot)
	if not _slot.configure_nodes(pack,Slots.SLOT_MEMBER,scope,fields).ok:return false
	var icon:=Images.describe_item_class(int(token.class_id))
	if not Native.show_item(_slot,Slots.ICON,icon,hud):return false
	_slot.position=Vector2(37.5,-37.5)
	name="TwilightConfirmation"
	z_index=400
	mouse_filter=Control.MOUSE_FILTER_STOP
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	resized.connect(_fit)
	_fit()
	return true

func _ignore(_event: InputEvent) -> void:pass

func _fit() -> void:
	_scene.scale=Vector2.ONE*minf(size.x/_design.x,size.y/_design.y)
	_scene.position=size*0.5

func dismiss() -> void:
	hide()
	name="CompletedConfirmation"
	queue_free()

func _close() -> Dictionary:
	dismiss()
	return {"ok":true}

func _input(event: InputEvent) -> void:
	if is_visible_in_tree() and event is InputEventKey and event.pressed and not event.echo and event.keycode==KEY_ESCAPE:
		dismiss()
		get_viewport().set_input_as_handled()
