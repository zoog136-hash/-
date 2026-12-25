extends RefCounted
## Two quick taps skip what is left of a result's presentation (user decision
## 2026-12-26 "여러줄이 가능 이펙트는 더블클릭시 스킵되도록"). Every result is
## committed and saved before it is shown; a skip only runs the remaining clips
## to their ends, so their own callbacks build the final state.
##
## source_main_hud asks here first at every touch. A window takes part with
##   skippable() -> bool: something of it is still playing (or closed cards wait);
##   skip_presentation() -> bool: one step towards the end, called once a frame;
##     false ends the skip;
##   plays_on() -> bool (optional): it goes on by itself after the skip (다중
##     강화, fast), so only the second tap itself is used up;
##   presentation_scene() -> Node (optional): what is drawn, when not _scene.
## Only a presentation that is drawn with nothing open over it counts: a tap on
## a keypad, a question or any other window above it is that window's own.
## Both taps must fall into the same presentation, so a double tap on 강화 시작
## does not skip what its first tap started. The second tap presses nothing, and
## no other touch does until TouchGuard.SECONDS after the final state. When the
## first tap itself ended or replaced the presentation, the second one only does
## nothing; when it opened something over it, the second one is an ordinary tap.
const TouchGuard=preload("res://scripts/ui/touch_guard.gd")
const Scene=preload("res://scripts/ui/original_ui/sprite_scene.gd")
const GAP_MS: int=350
const REACH: float=150.0
## Longer than any clip or reel, in seconds.
const FAR: float=100000.0
## A reel's Tween, or the SceneTreeTimer to a node's next clip.
const CLOCK: StringName=&"presentation_clock"
var _windows: Callable
var _on_top: Callable
var _pressed_at: int=-GAP_MS
## The window and the scene the first tap fell into.
var _shown: Array=[]
var _root: WeakRef
var _point: Vector2
var _down: bool=false

## `windows` returns the windows that may present; `on_top` (scene, point)
## tells whether nothing that takes touches lies over a scene.
func _init(windows: Callable, on_top: Callable) -> void:
	_windows=windows
	_on_top=on_top

## True when `event` is the second tap: it is used up.
func tap(event: InputEvent, host: Node) -> bool:
	if not event is InputEventScreenTouch:return false
	if not event.pressed:
		_down=false
		return false
	var now: int=Time.get_ticks_msec()
	var second: bool=not _down and now-_pressed_at<=GAP_MS and _point.distance_to(event.position)<=REACH
	_down=true
	_point=event.position
	var window: RefCounted=presenting()
	var shown: Array=[] if window==null else [window.get_instance_id(),_scene_id(window)]
	var same: bool=shown==_shown
	var first: Variant=_root.get_ref() if _root!=null else null
	_shown=shown
	_root=null if window==null else weakref(scene_of(window))
	if not second:
		_pressed_at=now if window!=null else -GAP_MS
		return false
	_pressed_at=-GAP_MS
	if window==null and _drawn(first) and not _on_top.call(first,_point):return false
	var seconds: float=0.0 if same and window!=null and window.has_method("plays_on") and window.plays_on() else TouchGuard.SECONDS
	TouchGuard.hold(host,seconds,step if same else Callable(),event.index)
	return true

static func _scene_id(window: RefCounted) -> int:
	var scene: Variant=window.get("_scene")
	return scene.get_instance_id() if is_instance_valid(scene) else 0

static func scene_of(window: RefCounted) -> Node:
	var scene: Variant=window.presentation_scene() if window.has_method("presentation_scene") else window.get("_scene")
	return scene if is_instance_valid(scene) else null

static func _drawn(scene: Variant) -> bool:
	return is_instance_valid(scene) and scene is CanvasItem and not scene.is_queued_for_deletion() and scene.is_visible_in_tree()

func presenting() -> RefCounted:
	for window: Variant in _windows.call():
		if not window is RefCounted or not window.has_method("skippable"):continue
		var scene: Node=scene_of(window)
		if _drawn(scene) and window.skippable() and _on_top.call(scene,_point):return window
	return null

func step() -> bool:
	var window: RefCounted=presenting()
	return window!=null and window.skip_presentation()

## Whether a clip that ends plays in `root`.
static func running(root: Variant) -> bool:
	return is_instance_valid(root) and ([root]+root.find_children("*","Node2D",true,false)).any(_plays)

static func _plays(node: Variant) -> bool:
	return is_instance_valid(node) and node is Scene and node._playing and not node._loop and not node._clip.is_empty() and node.is_visible_in_tree()

## Runs every clip, reel and wait in `root` to its end; what they start then
## is left for the next step.
static func finish(root: Variant) -> bool:
	if not is_instance_valid(root):return false
	var ended: bool=false
	for node: Variant in [root]+root.find_children("*","",true,false):
		if not is_instance_valid(node):continue
		if node.has_meta(CLOCK):
			var clock: Variant=node.get_meta(CLOCK)
			node.remove_meta(CLOCK)
			if clock is Tween and clock.is_valid():
				ended=true
				clock.custom_step(FAR)
			elif clock is SceneTreeTimer and clock.time_left>0.0:
				ended=true
				clock.time_left=0.0
		if _plays(node):
			ended=true
			node._advance_playback(FAR)
	return ended
