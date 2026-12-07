extends Node2D
## The original Cocos Slider of Option_Slider_A / Option_Slider_B (the
## renderer mounts no Slider widget): its own bar (barFileNameData), progress
## (progressBarData, cut at the percent) and ball (ballNormalData /
## ballPressedData) pictures from the original atlas, centred on the slider
## project's position, with a touch area of the slider's size. A press or drag
## along the bar sets the percent (0..100); `changed(percent, final)` reports
## each move and the release. Vertical drags pass to the list behind it.
signal changed(percent: int, final: bool)
const MATERIAL=preload("res://scripts/ui/original_ui/source_material.gd")
var percent: int=0
var size: Vector2=Vector2(320.0,22.0)
var _bar: Sprite2D
var _progress: Sprite2D
var _ball: Sprite2D
var _ball_normal: Texture2D
var _ball_pressed: Texture2D
var _area: Control
var _press: Vector2=Vector2.INF
var _sliding: bool=false
var _pass: Callable

## `options` is the original SliderOptions record (Option_Slider_A/B).
func setup(pack: RefCounted, options: Dictionary, extent: Vector2, value: int, pass_drag: Callable=Callable()) -> bool:
	name="OriginalOptionSlider"
	size=extent
	_pass=pass_drag
	var bar: Texture2D=_texture(pack,options.get("barFileNameData",{}))
	var progress: Texture2D=_texture(pack,options.get("progressBarData",{}))
	_ball_normal=_texture(pack,options.get("ballNormalData",{}))
	_ball_pressed=_texture(pack,options.get("ballPressedData",{}))
	if bar==null or progress==null or _ball_normal==null:return false
	_bar=_sprite(bar)
	_bar.scale=Vector2(size.x/float(bar.get_width()),1.0)
	_progress=_sprite(progress)
	_progress.centered=false
	_progress.region_enabled=true
	_ball=_sprite(_ball_normal)
	_area=Control.new()
	_area.name="OriginalOptionSliderTouch"
	var height: float=maxf(size.y,float(_ball_normal.get_height()))+16.0
	_area.position=Vector2(-size.x*0.5-12.0,-height*0.5)
	_area.size=Vector2(size.x+24.0,height)
	_area.mouse_filter=Control.MOUSE_FILTER_STOP
	_area.gui_input.connect(_input_area)
	add_child(_area)
	set_percent(value)
	return true

static func _texture(pack: RefCounted, reference: Variant) -> Texture2D:
	if not reference is Dictionary or str(reference.get("path","")).is_empty() or pack==null:return null
	return pack.texture(reference,true)

func _sprite(texture: Texture2D) -> Sprite2D:
	var sprite:=Sprite2D.new()
	sprite.texture=texture
	sprite.material=MATERIAL.original_default(texture)
	add_child(sprite)
	return sprite

func set_percent(value: int) -> void:
	percent=clampi(value,0,100)
	if _progress==null:return
	var texture: Texture2D=_progress.texture
	var width: float=size.x*float(percent)/100.0
	var source_width: float=float(texture.get_width())*float(percent)/100.0
	_progress.region_rect=Rect2(0.0,0.0,maxf(source_width,0.001),float(texture.get_height()))
	_progress.scale=Vector2(size.x/float(texture.get_width()),1.0)
	_progress.position=Vector2(-size.x*0.5,-float(texture.get_height())*0.5)
	_progress.visible=width>0.5
	_ball.position=Vector2(-size.x*0.5+width,0.0)

func _percent_at(local_x: float) -> int:
	return clampi(roundi((local_x-12.0)/size.x*100.0),0,100)

func _input_area(event: InputEvent) -> void:
	var touch: bool=event is InputEventScreenTouch or (event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT)
	if touch:
		if event.pressed:
			_press=event.position
			_sliding=false
			_ball.texture=_ball_pressed if _ball_pressed!=null else _ball_normal
			if _pass.is_valid():_pass.call(event)
			return
		_ball.texture=_ball_normal
		var tapped: bool=_press.is_finite() and not _sliding and _press.distance_to(event.position)<=12.0
		var slid: bool=_sliding
		_press=Vector2.INF
		_sliding=false
		if _pass.is_valid():_pass.call(event)
		if tapped or slid:
			set_percent(_percent_at(event.position.x))
			changed.emit(percent,true)
		return
	var drag: bool=event is InputEventScreenDrag or (event is InputEventMouseMotion and _press.is_finite())
	if not drag:return
	if not _sliding and _press.is_finite():
		var moved: Vector2=event.position-_press
		if absf(moved.y)>absf(moved.x) and absf(moved.y)>8.0:
			# A vertical drag scrolls the list behind the row.
			if _pass.is_valid():_pass.call(event)
			return
		if absf(moved.x)>8.0:_sliding=true
	if not _sliding:
		if _pass.is_valid():_pass.call(event)
		return
	set_percent(_percent_at(event.position.x))
	changed.emit(percent,false)

## Test and tooling entry: a tap at `fraction` (0..1) of the bar.
func tap_fraction(fraction: float) -> void:
	set_percent(roundi(clampf(fraction,0.0,1.0)*100.0))
	changed.emit(percent,true)

func touch_area() -> Control:
	return _area
