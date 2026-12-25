extends RefCounted
## The 켄트 성 공성전 on the original HUD (castle_war.gd owns every rule):
## - Hud_TopMenu's 공성전 button (Hud_Siege_Btn): 준비 중 in the declaration hour
##   and 진행 중 in the siege, with the time left; a tap opens the 공성전 window.
## - MainScene's siege time bar (Hud_Siege_Timbar, from the complete pack): who
##   holds the castle and how long until it is theirs.
## - SystemMessageScene's Notification_Bot: the end of a siege.
## Own choice: beside 복구 알림, which has the same authored place, the siege
## button moves to the top menu's left alarm place (Hud_Btn_Left).
const TREE = preload("res://scripts/ui/original_ui/source_main_named_tree.gd")
const SCENE = preload("res://scripts/ui/original_ui/sprite_scene.gd")
const COMPLETE = preload("res://scripts/ui/original_ui/source_complete_ui_scope.gd")
const ALARM = preload("res://scripts/ui/original_ui/source_main_death_alarm.gd")
const RULES = preload("res://scripts/siege523/castle_rules.gd")
const INDEX: String = "res://data/ui/current523_siege_rows_index.json"
const MENU: String = "UI/Main/Hud_TopMenu.csb"
const BUTTON: String = "UI/CsbFile/HudAlarm/Hud_Siege_Btn.csb"
const BUTTON_PROJECT: int = 24676
const PRESS: int = 296
const TIME: int = 2156
const PROGRESS: int = 1764
const NAME: int = 1416
## Hud_Btn_Right (-396) and Hud_Btn_Left (-470) of Hud_TopMenu.
const LEFT_STEP: float = -74.0
const BAR: String = "UI/Main/Hud_Siege_Timbar.csb"
## Hud_Siege_Timbar_Layout (600, 675) of MainScene.
const BAR_AT := Vector2(600.0,-675.0)
const NOTICE: String = "UI/SystemMessage/Notification_Bot.csb"
## Notification_Bot_Layout (600, 202.5) of SystemMessageScene.
const NOTICE_AT := Vector2(600.0,-202.5)
const NOTICE_CLIP: String = "Fx_Siege_Success"

var _pack: RefCounted
var _hud: WeakRef
var _button: Node2D
var _bar: Node2D
var _bar_out: Dictionary = {}
## The bar's pack, then the bar itself: one part a second from the declaration
## hour on (both at once took 156 ms on a PC, in the frame the siege began).
var _bar_pack: RefCounted
var _bar_tried: bool = false
var _notice: Node2D
var _shown: Dictionary = {}

func _init(pack: RefCounted, hud: Node) -> void:
	_pack = pack
	_hud = weakref(hud)

func button() -> Node2D: return _button if is_instance_valid(_button) else null
func bar() -> Node2D: return _bar if is_instance_valid(_bar) else null
func notice() -> Node2D: return _notice if is_instance_valid(_notice) else null

## `now`: castle_war.gd bar_status(), {} = nothing to show. Called once a second.
## True while the time bar is on the screen.
func refresh(now: Dictionary, menu_scene: Node2D, screen: Node2D, room: bool, alarm_shown: bool) -> bool:
	if now.is_empty():
		if is_instance_valid(_button): _button.hide()
		if is_instance_valid(_bar): _bar.hide()
		_shown = {}
		return false
	_refresh_button(now,menu_scene,alarm_shown)
	return _refresh_bar(now,screen,room)

func _refresh_button(now: Dictionary, menu_scene: Node2D, alarm_shown: bool) -> void:
	if not is_instance_valid(_button) and not _mount_button(menu_scene): return
	_button.visible = true
	_button.position.x = LEFT_STEP if alarm_shown else 0.0
	_text(TIME,"%02d:%02d" % [int(now.left)/60,int(now.left)%60])
	_text(PROGRESS,RULES.text("UITextData_Korean",19223,"진행 중") if now.war else RULES.text("UITextData_Korean",19213,"준비 중"))

func _text(offset: int, words: String) -> void:
	if _shown.get(offset) == words: return
	_shown[offset] = words
	_button.set_bound_text(offset,words)

func _mount_button(menu_scene: Node2D) -> bool:
	if not is_instance_valid(menu_scene) or not _pack.manifest.get("scenes",{}).has(BUTTON): return false
	var scope: Array[int] = []
	_collect(_pack.scene(BUTTON).get("nodeTree",{}),scope,false)
	var next = SCENE.new()
	var made: Dictionary = next.configure_project(_pack,MENU,BUTTON_PROJECT,{PRESS:{"role":"button","activate":open_window},
		TIME:{"role":"source_text","text":""},PROGRESS:{"role":"source_text","text":""},NAME:{"role":"static_source_text"}},scope)
	if not made.get("ok",false):
		next.free()
		return false
	ALARM._menu_root(menu_scene).add_child(next)
	var layout: Node = next.find_child("Hud_Siege_Btn_Layout",false,false)
	if layout is CanvasItem: layout.visible = true
	_button = next
	_shown = {}
	return true

func _collect(node: Dictionary, scope: Array[int], inside: bool) -> void:
	var offset: int = int(node.get("_offset",-1))
	inside = inside or offset == PRESS
	if inside: scope.append(offset)
	for child: Dictionary in node.get("children",[]): _collect(child,scope,inside)

func open_window() -> Dictionary:
	var hud: Node = _hud.get_ref()
	if hud == null or not hud.has_method("open_siege523"): return {"ok":false,"code":"source_siege_hud_window_unavailable"}
	hud.open_siege523()
	return {"ok":true,"handled":true,"opened":"siege523"}

## `room`: nothing else stands at the bar's place.
func _refresh_bar(now: Dictionary, screen: Node2D, room: bool) -> bool:
	var ready: bool = is_instance_valid(_bar)
	if not ready: _prepare_bar(screen)
	if not ready or not now.war or not room:
		if is_instance_valid(_bar): _bar.hide()
		return false
	if not _bar.visible:
		_bar.show()
		_bar.play("Timebar_On",false)
	_write("Nd_Timebar/Label",str(now.words))
	_write("Nd_Timebar/Label_Time","%02d:%02d" % [int(now.hold)/60,int(now.hold)%60])
	var at: Dictionary = TREE.locate(_bar,_bar_out,"Nd_Timebar/Bar")
	if at.get("ok",false): at.player.set_bound_percent(at.offset,clampf(float(now.percent),0.0,100.0))
	return true

func _write(suffix: String, words: String) -> void:
	if _shown.get(suffix) == words: return
	_shown[suffix] = words
	var at: Dictionary = TREE.locate(_bar,_bar_out,suffix)
	if at.get("ok",false): at.player.set_bound_text(at.offset,words)

func _prepare_bar(screen: Node2D) -> void:
	if _bar_tried or not is_instance_valid(screen): return
	if _bar_pack == null:
		_bar_pack = _pack if _pack.manifest.get("scenes",{}).has(BAR) else COMPLETE.open_selected(INDEX)
		_bar_tried = _bar_pack == null or not _bar_pack.manifest.get("scenes",{}).has(BAR)
		return
	_bar_tried = true
	_bar_out = {}
	var built: Dictionary = TREE.new(_bar_pack).scene_of(BAR,{"Nd_Timebar/Label":{"role":"source_text","text":""},
		"Nd_Timebar/Label_Time":{"role":"source_text","text":""},"Nd_Timebar/Bar":{"role":"source_percent","percent":100.0}},_bar_out)
	if not built.get("ok",false): return
	_bar = built.scene
	_bar.position = BAR_AT
	_bar.hide()
	screen.add_child(_bar)

func show_end(words: String, screen: Node2D) -> bool:
	if not is_instance_valid(screen) or not _pack.manifest.get("scenes",{}).has(NOTICE): return false
	var built: Dictionary = TREE.new(_pack).scene_of(NOTICE,{"Nd_Notice/Label_Notice":{"role":"source_text","text":words}},{})
	if not built.get("ok",false): return false
	if is_instance_valid(_notice): _notice.queue_free()
	var next: Node2D = built.scene
	next.position = NOTICE_AT
	next.z_index = 185
	screen.add_child(next)
	if not next.play(NOTICE_CLIP,false).get("ok",false):
		next.queue_free()
		return false
	next.clip_finished.connect(func(_clip: String) -> void: next.queue_free(),CONNECT_ONE_SHOT)
	_notice = next
	return true
