extends Node
## 절전 모드 (original PowerSavingModeSystem): the world is no longer drawn, the
## original SleepMode screen lies over everything, and the game goes on at its
## own speed with fewer frames (frame_hitch_probe).
##
## In: Btn_SleepMode of Hud_ButtonSet_Bottom_Left on the field, or the time of
## 설정 > 조작 > 자동 절전모드 사용 (authored default Off) without a touch; the
## original notice comes ten seconds before. Out: 절전모드 해제 or the back
## button. Every other touch and key ends here and never reaches the game.
##
## Drawing stops at the root viewport's canvas_cull_mask, as the original's
## RenderSkipManager: no node is hidden, moved or paused, so nothing that reads
## a node's visibility behaves differently. Everything of the game keeps its
## layer; only the nodes of this screen share SCREEN_BIT with the mask.
const Screen=preload("res://scripts/ui/original_ui/source_main_power_saving.gd")
const Router=preload("res://scripts/ui/original_ui/source_button_router.gd")
const Scene=preload("res://scripts/ui/original_ui/sprite_scene.gd")
const ExtendedPack=preload("res://scripts/ui/original_ui/source_extended_scene_pack.gd")
const Prefs=preload("res://scripts/ui/original_ui/source_option_prefs.gd")
const Probe=preload("res://scripts/boot/frame_hitch_probe.gd")
const Warnings=preload("res://scripts/ui/original_ui/source_option_warnings.gd")
const MapLoading=preload("res://scripts/boot/dungeon_loading.gd")
const BootLog=preload("res://scripts/boot/boot_progress_log.gd")
const UseText=preload("res://scripts/ui/use_refusal_text.gd")
## Visibility layer 19. Nothing else uses it (the scaled world has 20).
const SCREEN_BIT: int=1<<18
## Over every game layer, under the loading and installer screens (126, 127).
const LAYER: int=125
const REFRESH_SECONDS: float=0.5
const BATTERY_SECONDS: float=60.0
const NOTICE_MSEC: int=10000
const NOTICE=[UseText.TEXT_TABLE,42592,"자동 절전 모드 설정에 따라 10초 뒤 절전 모드 화면으로 전환됩니다."]
const BUTTONS="UI/Main/Hud_ButtonSet_Bottom_Left.csb"
const BUTTON_SPANS={BUTTONS:[107763978,7003,"6ebc04e961d7011db32590bd315b50e7703ee295fcc349ce529fa6a20c09363c"]}
const BUTTON: int=1364
## 추정: no scene of the client places this set (its code does). It stands in
## the lower left corner, right above the experience line.
const BUTTON_ORIGIN=Vector2(0.0,-34.0)

var _pack: RefCounted
var _hud: WeakRef
var _coordinates: WeakRef
var _button: Node2D
var _window: RefCounted
var _sleep_pack: RefCounted
var _layer: CanvasLayer
var _router: RefCounted
var _mask: int=0
var _started: int=0
var _tick: float=0.0
var _battery: int=-1
var _battery_at: int=-1
var _noticed: bool=false
## Counts of the last stay (tests and the phone record).
var last_result: Dictionary={}

static func create(pack: RefCounted, hud: Node, coordinates: Node2D) -> Node:
	var mode: Node=new()
	mode.name="PowerSavingMode"
	mode._pack=pack
	mode._hud=weakref(hud)
	mode._coordinates=weakref(coordinates)
	mode._mount_button()
	return mode

func _mount_button() -> void:
	var records: RefCounted=ExtendedPack.over(_pack,BUTTON_SPANS)
	var parent: Node=_coordinates.get_ref()
	if records==null or parent==null:return
	var scene:=Scene.new()
	var scope: Array[int]=[BUTTON]
	if not scene.configure_nodes(records,BUTTONS,scope,{BUTTON:{"role":"button","activate":Callable(self,"enter")}}).get("ok",false):
		scene.free()
		return
	scene.position=BUTTON_ORIGIN
	parent.add_child(scene)
	_button=scene

func has_button() -> bool:
	return is_instance_valid(_button)

func is_open() -> bool:
	return is_instance_valid(_layer)

func hud() -> Node:
	return _hud.get_ref() if _hud!=null else null

func world() -> Node:
	var owner: Node=hud()
	return owner.get_parent() if owner!=null else null

## The player is in play: no loading, class choice or character list.
func ready_to_enter() -> bool:
	var owner: Node=hud()
	var game: Node=world()
	if is_open() or game==null or not is_inside_tree() or get_tree().paused:return false
	if owner.get("class_picker_initial")==true or game.get("returning_to_character_lobby")==true:return false
	if game.get("_boot_overlay_active")==true and game.get("_boot_loading_finished")!=true:return false
	return not MapLoading.busy(game)

func enter() -> Dictionary:
	if not ready_to_enter():return {"ok":false,"code":"power_saving_not_in_play"}
	var host: Node2D=_coordinates.get_ref()
	if host==null:return {"ok":false,"code":"power_saving_host_missing"}
	if _sleep_pack==null:_sleep_pack=Screen.open_pack(_pack)
	if _sleep_pack==null:return _refuse({"ok":false,"code":"power_saving_screen_not_installed"})
	_window=Screen.new()
	var configured: Dictionary=_window.configure(_sleep_pack,hud())
	if not configured.get("ok",false):return _refuse(configured)
	_layer=CanvasLayer.new()
	_layer.name="PowerSavingScreen"
	_layer.layer=LAYER
	_layer.set_script(Catcher)
	_layer.mode=weakref(self)
	var root: Window=get_tree().root
	# Last in the tree: _input runs from there, so no other node sees a touch.
	root.add_child(_layer)
	var stage:=Node2D.new()
	stage.transform=host.get_global_transform()
	_layer.add_child(stage)
	var opened: Dictionary=_window.open_window(stage)
	if not opened.get("ok",false):
		_layer.queue_free()
		_layer=null
		return _refuse(opened)
	_window.released.connect(leave)
	# The release of a finger that holds the stick would end in this screen and
	# never reach it: let go now, or the character walks on.
	var stick: Variant=hud().get("joystick")
	if stick is Control and is_instance_valid(stick):stick.release_on_focus_loss()
	_router=Router.new()
	_started=Time.get_ticks_msec()
	_tick=0.0
	Warnings.last_attacker=""
	var record: Object=_record()
	if record!=null:record.begin_tally()
	_stop_drawing(root)
	Probe.power_saving=true
	last_result={"ok":true,"open":true}
	BootLog.mark("power_saving",{"on":true})
	_refresh()
	return last_result

func _refuse(result: Dictionary) -> Dictionary:
	_window=null
	last_result=result
	var owner: Node=hud()
	if owner!=null:owner.show_message("절전 모드 원본 화면을 열 수 없습니다")
	return result

func leave() -> void:
	if not is_open():return
	Probe.power_saving=false
	Probe.last_input_msec=Time.get_ticks_msec()
	_noticed=false
	_resume_drawing()
	_window.close()
	_window=null
	_router=null
	_layer.queue_free()
	_layer=null
	# Its records and pictures are not kept for the next time.
	_sleep_pack=null
	var record: Object=_record()
	if record!=null and record.has_method("end_tally"):record.end_tally()
	last_result={"ok":true,"open":false,"seconds":(Time.get_ticks_msec()-_started)/1000}
	BootLog.mark("power_saving",{"on":false,"seconds":last_result.seconds})

func _exit_tree() -> void:
	leave()

## --- Drawing ---------------------------------------------------------------------

func _stop_drawing(root: Window) -> void:
	_mask=root.canvas_cull_mask
	root.canvas_cull_mask=SCREEN_BIT
	_show_here(_layer)
	get_tree().node_added.connect(_added)
	_scaled_world(SubViewport.UPDATE_DISABLED)

func _resume_drawing() -> void:
	if get_tree()==null:return
	if get_tree().node_added.is_connected(_added):get_tree().node_added.disconnect(_added)
	get_tree().root.canvas_cull_mask=_mask
	_scaled_world(SubViewport.UPDATE_ALWAYS)

## Android draws the world in its own viewport (world_render_scale.gd).
func _scaled_world(mode: int) -> void:
	var game: Node=world()
	var scale: Node=game.get_node_or_null("WorldRenderScale") if game!=null else null
	if scale!=null and is_instance_valid(scale.viewport):scale.viewport.render_target_update_mode=mode

static func _show_here(node: Node) -> void:
	if node is CanvasItem:node.visibility_layer=SCREEN_BIT
	for child: Node in node.get_children(true):_show_here(child)

func _added(node: Node) -> void:
	if node is CanvasItem and is_instance_valid(_layer) and _layer.is_ancestor_of(node):node.visibility_layer=SCREEN_BIT

## --- Time --------------------------------------------------------------------------

func _process(delta: float) -> void:
	if is_open():
		_tick+=delta
		if _tick>=REFRESH_SECONDS:
			_tick=0.0
			_refresh()
		return
	var wait: int=Prefs.power_save_msec()
	if wait<=0:return
	var left: int=wait-(Time.get_ticks_msec()-Probe.last_input_msec)
	if left>NOTICE_MSEC:
		_noticed=false
		return
	if not ready_to_enter():return
	if left<=0:
		# Not again every frame where the screen cannot open.
		if not enter().get("ok",false):Probe.last_input_msec=Time.get_ticks_msec()
	elif not _noticed:
		_noticed=true
		hud().show_message(UseText.original(NOTICE))

func _refresh() -> void:
	if world()==null or world().get("returning_to_character_lobby")==true:
		leave()
		return
	var now: int=Time.get_ticks_msec()
	if _battery_at<0 or now-_battery_at>=int(BATTERY_SECONDS*1000.0):
		_battery_at=now
		_battery=battery_percent()
	var record: Object=_record()
	_window.update({"elapsed":(now-_started)/1000,"battery":_battery,"tally":record.tally() if record!=null else {},
		"attacker":Warnings.last_attacker,"attacked_age":float(now-Warnings.last_attacker_at)/1000.0})

## What the hunt brought, counted by its owner (the 오프라인 보상 record). A
## build without it shows no gains.
func _record() -> Object:
	var record: Variant=world().get("offline_reward") if world()!=null else null
	return record if record is Object and is_instance_valid(record) and record.has_method("begin_tally") and record.has_method("tally") else null

## The device's charge (0-100), -1 where it cannot be read: Godot has no call
## for it, the stock Android bridges reach BatteryManager
## (BATTERY_PROPERTY_CAPACITY 4).
static func battery_percent() -> int:
	if not OS.has_feature("android") or not Engine.has_singleton("AndroidRuntime"):return -1
	var context: Variant=Engine.get_singleton("AndroidRuntime").getApplicationContext()
	var manager: Variant=context.getSystemService("batterymanager") if context!=null else null
	var value: Variant=manager.getIntProperty(4) if manager!=null else null
	return int(value) if value is int and value>=0 and value<=100 else -1

## --- Touches -----------------------------------------------------------------------

func take(event: InputEvent) -> void:
	if event is InputEventScreenTouch or event is InputEventScreenDrag:_router.route(event,event.position,_window.buttons())
	elif event is InputEventKey and event.pressed and not event.echo and event.keycode==KEY_ESCAPE:leave()

const Catcher=preload("res://scripts/ui/original_ui/power_saving_input.gd")
