extends RefCounted
## The original HP potion slot: Hud_AutoSlot at its own place on the left end
## of Hud_PayLayout, over the existing slot (hud_v20: the potion, its count,
## tap to drink, long press to choose). Only the look moves here.
## What the client's Img_Option gear opens is not proven: it is drawn as
## authored and the whole slot stays one button.
const Scene=preload("res://scripts/ui/original_ui/sprite_scene.gd")
const Records=preload("res://scripts/ui/original_ui/source_selected_scene_records.gd")
const Router=preload("res://scripts/ui/original_ui/source_button_router.gd")
const Icons=preload("res://scripts/ui/original_ui/source_native_icon_scenes.gd")
const Images=preload("res://scripts/ui/source523_image_assets.gd")
const WALLET="UI/Main/Hud_PayLayout.csb"
const WALLET_SHA="74289dc69d7c3a53d9f48206f16d8ff0b9b30ce13b8b69153165663d844f61bf"
const PROJECT=436
const MEMBER="UI/Main/Hud_AutoSlot.csb"
## Read from the complete manifest: its icon is this slot's own picture place.
const SPANS={MEMBER:[101357006,16187,"ace5156e9ca5288f6bbd99deef2b392c84099728c7ad68d9c0e6d244530a8998"]}
const BUTTON=3144
const FRAME=2564
const ICON=2236
const AMOUNT=1812
const OPTION=1412
const HOLD_SECONDS=0.45
var _hud: WeakRef
var _scene: Node2D
var _hold: Timer
var _held: bool=false
var _shown: Array=[]

func is_mounted() -> bool:
	return is_instance_valid(_scene) and not _scene.is_queued_for_deletion()

## `wallet` is Hud_PayLayout's place in the header (HUDScene, Cocos y up).
func mount(pack: RefCounted, parent: Node2D, hud: Node, wallet: Vector2) -> bool:
	if pack==null or pack.manifest.get("files",{}).get(WALLET,{}).get("sha256")!=WALLET_SHA:return false
	var place: Dictionary=Scene._node_at_offset(pack.scene(WALLET).get("nodeTree",{}),PROJECT)
	var records: RefCounted=Records.selected(pack,SPANS,{MEMBER:[ICON]}) if place.get("classname")=="ProjectNode" else null
	if records==null:return false
	_hud=weakref(hud)
	var scene:=Scene.new()
	var scope: Array[int]=[BUTTON,FRAME,ICON,AMOUNT,OPTION]
	var built: Dictionary=scene.configure_nodes(records,MEMBER,scope,{
		BUTTON:{"role":"button","activate":_tapped},
		ICON:{"role":"source_asset_slot","visible":false},
		AMOUNT:{"role":"source_text","text":""}})
	if not built.get("ok",false):
		scene.free()
		return false
	var at: Array=place.options.nodeOptions.position
	scene.position=Vector2(wallet.x+at[0],-wallet.y-at[1])
	scene.scale=Vector2(place.options.nodeOptions.scale[0],place.options.nodeOptions.scale[1])
	_hold=Timer.new()
	_hold.one_shot=true
	_hold.wait_time=HOLD_SECONDS
	_hold.timeout.connect(_choose)
	scene.add_child(_hold)
	# The router hands a finger's press and release to this handler; a mouse
	# reaches the button's own rectangle.
	var button: Node2D=scene.source_nodes[BUTTON].get_meta("source_button")
	button.set_meta(Router.DRAG_META,_press)
	button._input_area.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventMouseButton:_press(event))
	parent.add_child(scene)
	_scene=scene
	return true

## The count and picture of the potion the slot drinks (only what changed).
func refresh(count: String, item_class_id: int) -> void:
	if not is_mounted():return
	if _shown.is_empty() or _shown[0]!=count:_scene.set_bound_text(AMOUNT,count)
	if _shown.is_empty() or _shown[1]!=item_class_id:
		_scene.set_bound_visible(ICON,false)
		if item_class_id>0:Icons.show_item(_scene,ICON,Images.describe_item_class(item_class_id),_hud.get_ref())
	_shown=[count,item_class_id]

func _press(event: InputEvent) -> void:
	if event is InputEventScreenDrag:return
	if event.is_pressed():
		_held=false
		_hold.start()
	else:_hold.stop()

func _choose() -> void:
	var hud: Object=_hud.get_ref()
	if hud==null or not is_mounted():return
	_held=true
	hud.call("open_hud_potion_choice")

func _tapped() -> Dictionary:
	var hud: Object=_hud.get_ref()
	if hud==null:return {"ok":false}
	# The release that ends a long press is not a tap.
	if _held:
		_held=false
		return {"ok":true,"held":true}
	hud.emit_signal("potion_pressed")
	return {"ok":true,"dispatched":true}
