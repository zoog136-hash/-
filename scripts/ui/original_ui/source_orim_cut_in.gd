extends RefCounted
## The original centre cut-in of the hero at the start of a 오림의 흔적 run:
## CutScene_OrimHero_*, clip PlayOn (5-130, 2.08 s), once, when the time left
## comes down to the row's RemainTime (405 in all 120 rows).
## OrimsTrailStageMessage (stage, hero) -> OrimsTrailMessage (words) ->
## OrimsTrailMessageType GroupID 22, Value -> ScreenEffect.EffectAssetId ->
## AssetView = the scene. No other moment of the run has a row of this group.
## - The banner's atlas is not in the basic phone pack, only in the add-ons from
##   a9 on. A worker checks its size and SHA-256, decodes it, cuts the banner out
##   and converts its alpha; the main thread uploads that one 1200x158 picture.
##   Without the file, or with another one, nothing is shown here and the entry
##   notice says the words as before. No other picture stands in for it.
## - It lies over the talk bands and under the windows; it takes no touch and
##   stops nothing. The scene and its picture are freed when the clip ends.
## TWILIGHT 추정: RemainTime counts the seconds left of the run's 420. A run built
## when that second has already come does not play it.
const ExtendedPack=preload("res://scripts/ui/original_ui/source_extended_scene_pack.gd")
const Talk=preload("res://scripts/ui/original_ui/source_orim_talk.gd")
const Tables=preload("res://scripts/resources/current523_definition_rows.gd")
const PMA=preload("res://scripts/ui/original_ui/cocos_premultiply_pixels.gd")
const Records=ExtendedPack.Records
const GROUP: int=22
const CLIP="PlayOn"
## MainScene's Screen_Effect_Layout, the middle of the screen.
const PLACE: Array=["UI/MainScene.csb",15116]
## ScreenEffect.ID -> [scene, its record's byte offset, length and SHA-256 in the
## complete manifest, the banner's node, the banner's frame in the atlas].
const SCENES: Dictionary={
	842:["UI/CsbFile/CutScene_OrimHero_Kaspa.csb",[44751058,130700,"e129764cefddd3c3e76ecf86cff0e7956256f5b72bd08ac605de6e27324ae54d"],7116,Rect2i(2,465,1200,158)],
	852:["UI/CsbFile/CutScene_OrimHero_Balthazar.csb",[44620282,130734,"c074584b54f588ce5f1a7ea841681e72b11264dbb4d9b0d9bb5dedef39f3f978"],7104,Rect2i(2,304,1200,158)],
	862:["UI/CsbFile/CutScene_OrimHero_Melchior.csb",[45012441,130805,"18292792766207f48a4f04966d175c5ef5728279616440765952138e2974f544"],7056,Rect2i(2,787,1200,158)],
	872:["UI/CsbFile/CutScene_OrimHero_Sema.csb",[45143287,130664,"9f911e7a210f4e74c87313d462c8d4e67ddaf2e9c11a8693680ef7033b22a475"],7084,Rect2i(2,948,1200,158)],
	1733:["UI/CsbFile/CutScene_OrimHero_Xeon.csb",[45273992,131213,"6e2c2823b91744b8549f2b34682f1c080e247cd68af146e7def5e3ae64d91967"],7100,Rect2i(2,1109,1200,158)],
	1743:["UI/CsbFile/CutScene_OrimHero_Mave.csb",[44881799,130597,"bee47e39496b0b067c050b81c768f8974ed2977867110db7b34d90910df8361e"],7072,Rect2i(2,626,1200,158)]}
const ATLAS="UI/UI_Resource/Atlas_Z_Fx_Seet_Cutscene_Orim.png"
const ATLAS_BYTES: int=1996933
const ATLAS_SHA="7507a5fd951c9b8881287d88db4ae43e8c0ab8d486cee5abd7f3c61ac4e93794"
## Reduced motion: this frame for the clip's time. Banner, words and light are all
## in, the flash has not begun, and the longest words have come inside a 16:9
## screen (they enter from the right and are cut at its edge before).
const STILL: float=107.0
const STILL_SECONDS: float=125.0/60.0

## One decoding. The worker reads path and region and writes banner and usec;
## the main thread reads those only after the task has ended.
class Job extends RefCounted:
	var path: String
	var region: Rect2i
	var owner: WeakRef
	var task: int=-1
	var cancelled: bool=false
	var banner: Image
	var usec: int=0

## [remaining seconds, words, ScreenEffect.ID] still to be played.
var line: Array=[]
## The line that was played, for the checks.
var said: Array=[]
var scene: Node2D
var worker_usec: int=0
## The folder of the installed originals; the checks set another one.
var originals: String=""
var _pack: RefCounted
var _pack_effect: int=0
var _job: Job
var _ready: bool=false
var _due: bool=false
var _still: bool=false
var _notice: String=""
var _hud: WeakRef

## The one row of GroupID 22 for this hero among the OrimsTrailStageMessage rows
## of a stage; [] when there is none, or not exactly one.
static func line_of(stage_messages: Array, character: int) -> Array:
	var found: Array=[]
	for link: Dictionary in stage_messages:
		if int(link.get("OrimsTrailCharacterID",0))!=character:continue
		var message: Dictionary=Tables.row("OrimsTrailMessage",int(link.get("MessageID",0)))
		var type: Dictionary=Tables.row("OrimsTrailMessageType",int(message.get("MessageTypeID",0)))
		if int(type.get("GroupID",0))!=GROUP:continue
		if not found.is_empty():return []
		found=[int(link.get("RemainTime",0)),str(Tables.row("DescData_Korean",int(message.get("DescID",0))).get("Description","")).replace("\r\n","\n").strip_edges(),int(type.get("Value",0))]
	return found if not found.is_empty() and found[1]!="" and SCENES.has(found[2]) else []

## Built with the run's screen; `part` as in source_orim_talk.mount.
func mount(pack: RefCounted, parent: Node, part: Callable, stage_messages: Array, character: int, left: int, still: bool, minimap: Variant, hud: Node) -> void:
	close()
	said=[]
	var next: Array=line_of(stage_messages,character)
	if next.is_empty() or left<=int(next[0]):return
	var path: String=_atlas_path()
	if path.is_empty():return
	var spec: Array=SCENES[next[2]]
	if _pack==null or _pack_effect!=int(next[2]):
		_pack=ExtendedPack.over(pack,{spec[0]:spec[1]})
		if _pack==null:return
		_pack_effect=int(next[2])
		var external: Dictionary=_pack.manifest.get("externally_bound_texture_nodes",{}).duplicate()
		external[spec[0]]=[spec[2]]
		_pack.manifest["externally_bound_texture_nodes"]=external
	# Bg_Panel is touch-enabled in the scene and would hold back the hero's walk.
	var built: Node2D=part.call(_pack,spec[0],{"Text_Desc":{"role":"source_text","text":next[1]},"Bg_Panel":{"touch_enabled":false}},{})
	if built==null:return
	scene=built
	scene.visible=false
	scene.z_index=clampi(Talk.depth(minimap)-Talk.depth(parent)+2,1,Talk.Z_MOST) if minimap is CanvasItem and is_instance_valid(minimap) else 1
	scene.clip_finished.connect(_ended)
	parent.add_child(scene)
	line=next
	_still=still
	_hud=weakref(hud)
	_job=Job.new()
	_job.path=path
	_job.region=spec[3]
	_job.owner=weakref(self)
	_job.task=WorkerThreadPool.add_task(_decode.bind(_job),false,"Orim cut-in picture")
	_watch(_job)

## "" unless the installed file has the original's size; what is in it is
## checked by the worker.
func _atlas_path() -> String:
	var folder: String=originals
	if folder.is_empty():
		var choice: Dictionary=Records.Images.original_ui_selection(OS.get_cmdline_user_args(),
			OS.get_environment("TWILIGHT_SOURCE523_UI_ICONS"),OS.get_environment("TWILIGHT_SOURCE523_UI_ICONS_SHA256"))
		if choice.get("sha256")!=Records.Scope.SELECTION_SHA:return ""
		folder=str(choice.path).get_base_dir().path_join("complete_pack/originals")
	var file:=FileAccess.open(folder.path_join(ATLAS),FileAccess.READ)
	return folder.path_join(ATLAS) if file!=null and file.get_length()==ATLAS_BYTES else ""

static func _decode(job: Job) -> void:
	var started: int=Time.get_ticks_usec()
	var bytes:=FileAccess.get_file_as_bytes(job.path)
	if job.cancelled or bytes.size()!=ATLAS_BYTES or Records.Source._sha256(bytes)!=ATLAS_SHA:return
	var page:=Image.new()
	if job.cancelled or page.load_png_from_buffer(bytes)!=OK or job.cancelled:return
	var banner:=page.get_region(job.region)
	banner.convert(Image.FORMAT_RGBA8)
	job.banner=PMA.convert(banner)
	job.usec=Time.get_ticks_usec()-started

## Always claims the task, also after the run's screen is gone.
static func _watch(job: Job) -> void:
	while job.task>=0 and not WorkerThreadPool.is_task_completed(job.task):
		await (Engine.get_main_loop() as SceneTree).process_frame
	if job.task>=0:WorkerThreadPool.wait_for_task_completion(job.task)
	var cut_in: Variant=job.owner.get_ref()
	if cut_in!=null and not job.cancelled:cut_in._decoded(job)

func _decoded(job: Job) -> void:
	_job=null
	worker_usec=job.usec
	if not is_instance_valid(scene) or job.banner==null or not _show(job.banner):
		_fail()
		return
	_ready=true
	_notice=""
	if _due:_play()

func _show(banner: Image) -> bool:
	var texture:=ImageTexture.create_from_image(banner)
	texture.set_meta("cocos_premultiplied",true)
	var node: int=SCENES[line[2]][2]
	return scene.set_bound_source_asset_result(node,{"ok":true,"texture":texture,"status":"original_ui_atlas_frame","provenance":{"member":{"format":"PNG","path":ATLAS,"sha256":ATLAS_SHA}}}).get("ok",false) \
		and scene.set_bound_visible(node,true).get("ok",false)

## The picture turned out unusable: the words come as the entry notice after all.
func _fail() -> void:
	var words: String=_notice
	var hud: Variant=_hud.get_ref() if _hud!=null else null
	close()
	if words!="" and hud!=null:hud.show_message(words)

## True when the cut-in will say the entry's words, so that no notice is needed.
func takes(words: String) -> bool:
	if line.is_empty() or not is_instance_valid(scene):return false
	if not _ready:_notice=words
	return true

func update(left: int) -> void:
	if _due or line.is_empty() or left>int(line[0]):return
	_due=true
	if _ready:_play()

func _play() -> void:
	said=line
	scene.visible=true
	scene.play(CLIP)
	if not _still:return
	scene.stop()
	scene.seek_frame(STILL)
	scene.create_tween().tween_callback(_ended.bind(CLIP)).set_delay(STILL_SECONDS)

func _ended(_clip: String) -> void:
	close()

func is_playing() -> bool:
	return is_instance_valid(scene) and scene.visible

func close() -> void:
	if _job!=null:_job.cancelled=true
	_job=null
	if is_instance_valid(scene) and not scene.is_queued_for_deletion():
		scene.hide()
		scene.queue_free()
	scene=null
	line=[]
	_ready=false
	_due=false
	_notice=""
