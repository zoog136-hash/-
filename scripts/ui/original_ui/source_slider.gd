extends Node2D
## Original UISlider (Cocos ui::Slider): its bar, progress bar and ball
## renderers over the authored extent, and the percent a touch selects.
##
## The bar is stretched over the slider's size, the progress bar shows the
## left `percent` of it (as a LoadingBar does) and the ball sits at that
## percent, centred on the bar. A touch (or a mouse press) on the slider
## moves the ball to the touched point and dragging follows the finger; the
## bound callback receives the final percent on release (Cocos
## ON_SLIDEBALL_UP). Sliders sharing a parent (a min / max range pair drawn
## over one bar) hand a touch to the one whose ball is nearer.
const MATERIAL=preload("res://scripts/ui/original_ui/source_material.gd")
const SLIDER_META="source_slider"

var percent: float=0.0
var enabled: bool=true
var _extent:=Vector2.ZERO
var _bar: Sprite2D
var _progress: Sprite2D
var _progress_texture: Texture2D
var _ball: Sprite2D
var _ball_textures: Dictionary={}
var _callback: Callable
var _moving: Callable
var _input_area: Control
## The slider a press on this one is driving (this or a nearer sibling).
var _driving: Node2D

func configure(pack: RefCounted, options: Dictionary) -> Dictionary:
	var widget: Dictionary=options.widgetOptions
	if bool(widget.get("ignoreSize",false)):return {"ok":false,"error":"unverified_intrinsic_slider_size"}
	if bool(options.get("scale9Enabled",false)):return {"ok":false,"error":"unsupported_slider_scale9"}
	_extent=Vector2(widget.size[0],widget.size[1])
	var bar_ref: Dictionary=options.get("barFileNameData",{})
	if not str(bar_ref.get("path","")).is_empty():
		_bar=_sprite(pack,bar_ref)
		if _bar==null:return {"ok":false,"error":"original_slider_bar_texture_missing"}
		_bar.centered=false
		_bar.scale=_extent/_bar.texture.get_size()
		_bar.position=Vector2(0,-_extent.y)
	var progress_ref: Dictionary=options.get("progressBarData",{})
	if not str(progress_ref.get("path","")).is_empty():
		_progress=_sprite(pack,progress_ref)
		if _progress==null:return {"ok":false,"error":"original_slider_progress_texture_missing"}
		_progress_texture=_progress.texture
		_progress.centered=false
		_progress.region_enabled=true
		_progress.region_filter_clip_enabled=true
		_progress.scale=_extent/_progress_texture.get_size()
		_progress.position=Vector2(0,-_extent.y)
	for state: String in ["normal","pressed","disabled"]:
		var field: String={"normal":"ballNormalData","pressed":"ballPressedData","disabled":"ballDisabledData"}[state]
		var reference: Dictionary=options.get(field,{})
		if str(reference.get("path","")).is_empty():continue
		var texture: Texture2D=pack.texture(reference,true)
		if texture==null:return {"ok":false,"error":"original_slider_ball_texture_missing:"+field}
		_ball_textures[state]=texture
	if not _ball_textures.has("normal"):return {"ok":false,"error":"original_slider_ball_missing"}
	_ball=Sprite2D.new()
	_ball.name="Ball"
	add_child(_ball)
	set_enabled(bool(options.get("displaystate",1)))
	set_source_percent(float(options.get("percent",0)))
	return {"ok":true}

func _sprite(pack: RefCounted, reference: Dictionary) -> Sprite2D:
	var texture: Texture2D=pack.texture(reference,true)
	if texture==null:return null
	var sprite:=Sprite2D.new()
	sprite.texture=texture
	sprite.material=MATERIAL.original_default(texture)
	add_child(sprite)
	return sprite

func set_source_percent(value: float) -> void:
	percent=clampf(value,0.0,100.0) if is_finite(value) else 0.0
	if _progress!=null:
		var width: float=_progress_texture.get_width()*percent/100.0
		_progress.visible=width>0.0
		_progress.region_rect=Rect2(0,0,width,_progress_texture.get_height())
	_ball.position=Vector2(_extent.x*percent/100.0,-_extent.y/2.0)

func set_enabled(value: bool) -> void:
	enabled=value
	_show_ball("normal" if enabled else "disabled")

func _show_ball(state: String) -> void:
	var texture: Texture2D=_ball_textures.get(state,_ball_textures.normal)
	_ball.texture=texture
	_ball.material=MATERIAL.original_default(texture,state=="disabled" and not _ball_textures.has("disabled"))

## Binds the release callback (percent) and, optionally, a callback for every
## move while dragging. The touch area covers the slider and its ball.
func bind_activation(callback: Callable, moving: Callable=Callable()) -> void:
	_callback=callback
	_moving=moving
	set_meta(SLIDER_META,true)
	var reach: float=maxf(_extent.y,_ball_textures.normal.get_height())
	_input_area=Control.new()
	_input_area.name="OriginalSliderInput"
	_input_area.position=Vector2(-reach/2.0,-_extent.y/2.0-reach/2.0)
	_input_area.size=Vector2(_extent.x+reach,reach)
	_input_area.mouse_filter=Control.MOUSE_FILTER_STOP
	_input_area.gui_input.connect(_source_input)
	add_child(_input_area)

func input_area() -> Control:
	return _input_area

## The percent at `point` (this slider's local coordinates).
func percent_at(point: Vector2) -> float:
	return clampf(point.x/_extent.x*100.0,0.0,100.0) if _extent.x>0.0 else 0.0

func ball_global() -> Vector2:
	return _ball.global_position

func _source_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		if event.button_index!=MOUSE_BUTTON_LEFT or event.device==InputEvent.DEVICE_ID_EMULATION:return
	elif event is InputEventMouseMotion:
		if event.device==InputEvent.DEVICE_ID_EMULATION or _driving==null:return
	elif not (event is InputEventScreenTouch or event is InputEventScreenDrag):return
	_input_area.accept_event()
	var point: Vector2=_input_area.get_global_transform_with_canvas()*event.position
	if (event is InputEventScreenTouch or event is InputEventMouseButton) and event.pressed:
		if not enabled:return
		_driving=_nearest(point)
		_driving._press(point)
	elif event is InputEventScreenTouch or event is InputEventMouseButton:
		if _driving!=null:
			var driven: Node2D=_driving
			_driving=null
			driven._release(point)
	elif _driving!=null:
		_driving._drag(point)

## This slider or a sibling slider whose ball is nearer the touch.
func _nearest(canvas_point: Vector2) -> Node2D:
	var best: Node2D=self
	var best_distance: float=absf(_canvas_ball().x-canvas_point.x)
	var holder: Node=get_parent().get_parent().get_parent() if get_parent()!=null and get_parent().get_parent()!=null else null
	if holder==null:return best
	for sibling: Node in holder.get_children():
		var origin: Node=sibling.get_node_or_null("SourceContentOrigin")
		if origin==null or not (sibling as CanvasItem).is_visible_in_tree():continue
		for child: Node in origin.get_children():
			if child==self or not child.has_meta(SLIDER_META) or not child.enabled:continue
			var distance: float=absf(child._canvas_ball().x-canvas_point.x)
			if distance<best_distance:
				best=child
				best_distance=distance
	return best

func _canvas_ball() -> Vector2:
	return _ball.get_global_transform_with_canvas().origin

func _local(canvas_point: Vector2) -> Vector2:
	return get_global_transform_with_canvas().affine_inverse()*canvas_point

func _press(canvas_point: Vector2) -> void:
	_show_ball("pressed")
	_drag(canvas_point)

func _drag(canvas_point: Vector2) -> void:
	set_source_percent(percent_at(_local(canvas_point)))
	if _moving.is_valid():_moving.call(percent)

func _release(canvas_point: Vector2) -> void:
	set_source_percent(percent_at(_local(canvas_point)))
	_show_ball("normal" if enabled else "disabled")
	if _callback.is_valid():_callback.call(percent)
