extends RefCounted
## Existing 3 s name-only policy. The client authors this as an item title.
## TWILIGHT deliberately shares the item presentation with skill taps.
const Scene=preload("res://scripts/ui/original_ui/sprite_scene.gd")
const MEMBER="UI/CommonUi/Common_LineDescPopup.csb"
const OFFSET=30478112
const LENGTH=13471
const DIGEST="72158d6e6156ea1cc8cdb8e6a3105a46120842b94c29cdf7a1199359658c0159"
const BACK=576
const TITLE=188
var _scene: Node2D
var _key: String=""
var _size:=Vector2.ZERO
var _text_fits:=false

static func read_record(path: String) -> Dictionary:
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

func _mount(pack: RefCounted, path: String, hint: Label) -> void:
	var record:=read_record(path)
	if record.is_empty():return
	var reads: Dictionary={}
	reads["scene|"+str(pack.get_instance_id())+"|"+MEMBER]=record
	var view:=Scene.new()
	var built:=view.configure_nodes(pack,MEMBER,[BACK,TITLE],{TITLE:{"role":"source_text","text":""}},"",reads)
	if not built.ok:
		view.free()
		return
	var size: Array=view.source_nodes[BACK].get_meta("source_size")
	_size=Vector2(size[0],size[1])
	_scene=view
	_scene.name="OriginalLineDesc"
	hint.add_child(_scene)

# Called once for a new tap. Never hash, open a file or shape text while
# tracking a moving slot. The existing Label owns the deadline and visibility.
func present(hint: Label, controller: Node, rgb: Array=[]) -> void:
	reset(hint)
	if not is_instance_valid(controller) or not is_instance_valid(controller.get("_pack")):return
	var pack: RefCounted=controller._pack
	var icons:=OS.get_environment("TWILIGHT_SOURCE523_UI_ICONS")
	if icons.is_empty():return
	var key:=str(pack.get_instance_id())+"|"+icons
	if key!=_key or (is_instance_valid(_scene) and _scene.get_parent()!=hint):
		if is_instance_valid(_scene):_scene.queue_free()
		_scene=null
		_key=key
		_mount(pack,icons.get_base_dir().path_join("complete_pack/original_ui.json"),hint)
	if not is_instance_valid(_scene):return
	_scene.hide()
	if not _scene.set_bound_text(TITLE,hint.text).ok or not _scene.set_bound_color(TITLE,rgb).ok:return
	var label: Node2D=_scene.source_nodes[TITLE].get_meta("source_text")
	_text_fits=label.source_lines.size()==1 and label.source_block().size.x<=_size.x

func reset(hint: Label) -> void:
	_text_fits=false
	if is_instance_valid(_scene):_scene.hide()
	hint.self_modulate.a=1.0

## Height the shown band takes in the hint's parent (0: the hint's own text shows).
func height(hint: Label, controller: Node) -> float:
	if not _text_fits or not is_instance_valid(_scene):return 0.0
	return _size.y*(hint.get_parent().get_global_transform_with_canvas().affine_inverse()*controller._coordinates.get_global_transform_with_canvas()).get_scale().x

func position_at(hint: Label, controller: Node, slot: Rect2, bounds: Rect2, gap: float) -> void:
	if not _text_fits or not is_instance_valid(_scene):return
	var inverse: Transform2D=hint.get_parent().get_global_transform_with_canvas().affine_inverse()
	var factor: float=(inverse*controller._coordinates.get_global_transform_with_canvas()).get_scale().x
	var size:=_size*factor
	_scene.visible=factor>0 and bounds.size.x>=size.x and slot.position.y-gap-size.y>=bounds.position.y
	hint.self_modulate.a=0.0 if _scene.visible else 1.0
	if not _scene.visible:return
	_scene.scale=Vector2.ONE*factor
	_scene.position=Vector2(clampf(slot.get_center().x,bounds.position.x+size.x/2,bounds.end.x-size.x/2),slot.position.y-gap-size.y/2)-hint.position
