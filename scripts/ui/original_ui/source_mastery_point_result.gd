extends Control
## Static final pose of the original Mastery_SystemMessage. Only a committed
## point purchase can present it. Editor amounts, the pre-roll maximum and
## gauge/roulette timing are not evidence for the actual grant.
const Scene=preload("res://scripts/ui/original_ui/sprite_scene.gd")
const Kit=preload("res://scripts/ui/original_ui/source_main_window_kit.gd")
const MEMBER="UI/Mastery/Mastery_SystemMessage.csb"
const OFFSET=125053630
const LENGTH=537808
const DIGEST="366b34783ba1a3cb927f5383c6b2cb9ec09dc56fb5b263df00ae5d82192456f9"
const TITLE=26652
const RESULT=25820
const PROMPT=3048
const CLOSE=2420
const SCOPE: Array[int]=[28772,28168,27724,27372,27032,TITLE,RESULT,PROMPT,CLOSE]
var _scene: Node2D
var _design: Vector2

static func read_result(path: String) -> Dictionary:
	var file:=FileAccess.open(path,FileAccess.READ)
	if file==null or file.get_length()<OFFSET+LENGTH:return {}
	file.seek(OFFSET)
	var bytes:=file.get_buffer(LENGTH)
	file.close()
	var digest:=HashingContext.new()
	digest.start(HashingContext.HASH_SHA256)
	digest.update(bytes)
	if bytes.size()!=LENGTH or digest.finish().hex_encode()!=DIGEST:return {}
	return JSON.parse_string(bytes.get_string_from_utf8())

func configure(pack: RefCounted, design: Vector2, weapon: String, amount: int, cache: Dictionary) -> bool:
	if amount<=0 or weapon.is_empty() or minf(design.x,design.y)<=0:return false
	var icons:=OS.get_environment("TWILIGHT_SOURCE523_UI_ICONS")
	if icons.is_empty():return false
	# One bounded, checked read per open mastery window. A pack change or
	# closing the feature releases the same scratch used for its other trees.
	var key: String=MEMBER+"|"+icons
	if not cache.has(key):
		var record:=read_result(icons.get_base_dir().path_join("complete_pack/original_ui.json"))
		if record.is_empty():return false
		cache[key]=record
	var reads: Dictionary={}
	reads["scene|"+str(pack.get_instance_id())+"|"+MEMBER]=cache[key]
	var bindings: Dictionary={
		TITLE:{"role":"source_text","text":weapon},
		RESULT:{"role":"source_text","visible":true,"text":"숙련치 %s 획득!" % Kit._number(amount)},
		PROMPT:{"role":"static_source_text"},
		CLOSE:{"role":"button","activate":Callable(self,"_close")}}
	var scene:=Scene.new()
	var built:=scene.configure_nodes(pack,MEMBER,SCOPE,bindings,"Fx_Active_End_Loop",reads)
	if not built.ok:
		scene.free()
		return false
	# Frame 445 has the original fully illuminated touch prompt.
	scene.seek_frame(445)
	if not scene.source_nodes.has(CLOSE) or not scene.source_nodes[CLOSE].has_meta("source_button"):
		scene.free()
		return false
	_scene=scene
	_design=design
	name="TwilightConfirmation"
	z_index=400
	mouse_filter=Control.MOUSE_FILTER_STOP
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(scene)
	resized.connect(_fit)
	_fit()
	return true

func _fit() -> void:
	_scene.scale=Vector2.ONE*minf(size.x/_design.x,size.y/_design.y)
	_scene.position=size*0.5

func dismiss() -> void:
	hide()
	name="CompletedConfirmation"
	queue_free()

func _close() -> Dictionary:
	preload("res://scripts/ui/touch_guard.gd").hold(self)
	dismiss()
	return {"ok":true}

func _input(event: InputEvent) -> void:
	if is_visible_in_tree() and event is InputEventKey and event.pressed and not event.echo and event.keycode==KEY_ESCAPE:
		dismiss()
		get_viewport().set_input_as_handled()
