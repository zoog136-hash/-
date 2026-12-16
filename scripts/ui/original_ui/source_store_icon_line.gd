extends RefCounted
## One visible buyback line at a time. The worker sees ONLY the verified
## compressed bytes and dimensions of its cold static PNGs. All selections,
## compact record reads, LRU operations, uploads and slot changes stay on Main.
const Images=preload("res://scripts/ui/source523_image_assets.gd")
const Pixels=preload("res://scripts/ui/original_ui/source_asset_pixels.gd")
const PMA=preload("res://scripts/ui/original_ui/cocos_premultiply_pixels.gd")

var _task: int=-1
var _scene_id: int=0
var _owner: WeakRef
var _slots: Dictionary={}

func prepare(scene: Node2D, records: Array, first: int, rows: Array, base: int, deadline: int) -> void:
	var pack:=Images.active()
	if not pack is Source523ImagePack:return
	_owner=weakref(pack)
	_scene_id=scene.get_instance_id()
	var jobs: Array[Dictionary]=[]
	var previous: Dictionary={}
	for i: int in range(first,records.size()):
		if base+i>=rows.size() or (i>first and Time.get_ticks_usec()>=deadline):break
		var record: Dictionary=records[i]
		if not Images.recognized_item(record):break
		var title:=str(rows[base+i].get("name",""))
		if previous.get("title")==title and previous.record==record:
			_slots[i]=previous
			continue
		var png: Dictionary={}
		var info:=Images.prepare_item(record,title,png)
		var slot: Dictionary={"info":info,"record":record,"title":title,"png":png}
		_slots[i]=slot
		if not png.is_empty():jobs.append(png)
		previous=slot if not png.is_empty() or info.get("texture") is Texture2D else {}
	if not jobs.is_empty():
		_task=WorkerThreadPool.add_task(_decode.bind(jobs),false,"NPC store PNG")
		if _task<0:_decode(jobs)

static func _decode(jobs: Array[Dictionary]) -> void:
	for job: Dictionary in jobs:
		var image:=Image.new()
		var started:=Time.get_ticks_usec()
		var error:=image.load_png_from_buffer(job.bytes)
		job.decode_us=Time.get_ticks_usec()-started
		job.erase("bytes")
		if error!=OK or image.is_empty() or image.get_width()!=job.width or image.get_height()!=job.height:continue
		job.image=image
		var rgba:=image
		if rgba.get_format()!=Image.FORMAT_RGBA8:
			rgba=image.duplicate() as Image
			rgba.convert(Image.FORMAT_RGBA8)
		job.pma=PMA.convert(rgba)

func matches(scene: Node2D, index: int) -> bool:
	return _scene_id==scene.get_instance_id() and _slots.has(index) and _owner.get_ref()==Images.active()

func ready() -> bool:
	if _task<0:return true
	if not WorkerThreadPool.is_task_completed(_task):return false
	WorkerThreadPool.wait_for_task_completion(_task)
	_task=-1
	return true

func take(index: int) -> Dictionary:
	var slot: Dictionary=_slots[index]
	_slots.erase(index)
	var png: Dictionary=slot.png
	if not png.has("image"):
		if slot.info.get("source_status")=="pending_icon_png":
			Images._apply_icon(slot.info,{"ok":false,"status":"original_image_decode_failed"})
		return slot
	var owner: Source523ImagePack=_owner.get_ref()
	var texture: Texture2D=owner._finish_item_png(png)
	if texture!=null:
		Images._apply_icon(slot.info,{"ok":true,"status":"verified_original_texture","texture":texture})
		if png.has("pma"):slot.info.texture=Pixels.upload_item(slot.info,png.pma)
	else:
		Images._apply_icon(slot.info,{"ok":false,"status":"manifest_sha_mismatch"})
	png.erase("image")
	png.erase("pma")
	return slot

## Abandoned work holds no rows, scenes, reader or saved state. Reap just
## the pool ticket after it finishes, even if the window never reopens.
func cancel() -> void:
	_slots.clear()
	if _task>=0:
		_reap(_task)
		_task=-1

static func _reap(ticket: int) -> void:
	while not WorkerThreadPool.is_task_completed(ticket):
		await Engine.get_main_loop().process_frame
	WorkerThreadPool.wait_for_task_completion(ticket)
