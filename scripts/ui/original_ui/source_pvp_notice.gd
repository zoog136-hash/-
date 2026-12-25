extends Node2D
## A PvP message on the field: the original chat bubble (UI/Overhead/
## NameCard_TextBoxLayout) and the emoticon over the speaker, in the order of
## UIOverhead (TextChat 102, Emoticon 103, further from the head), and the
## 조롱 banner PVPBook_Hud_Message. Nothing exists while no message shows: a
## tenth-second Timer moves a message and frees it after PVPEffectDuration.
## Left out: the sample pictures of the overhead emoticon scenes (a frame is
## one 64x64 sprite there) and the sounds (in no installed pack).
const Kit=preload("res://scripts/ui/original_ui/source_main_window_kit.gd")
const ExtendedPack=preload("res://scripts/ui/original_ui/source_extended_scene_pack.gd")
const SOURCE=preload("res://scripts/ai_users/pvp_message_source523.gd")
const OVERHEAD=preload("res://scripts/ui/original_ui/source_overhead.gd")
const FIELD_CAMERA=preload("res://scripts/maps/field_camera_scale.gd")
const BUBBLE="UI/Overhead/NameCard_TextBoxLayout.csb"
## [byte offset, length, SHA-256] in the complete manifest.
const SPANS={BUBBLE:[144709061,5267,"a15f467f0d97d2d3140cf3bdd1fc5703194a9e8b4395c4932834b5e99329b252"]}
const BANNER="UI/PVPBook/PVPBook_Hud_Message.csb"
const TEXT_NODE=632
const BG_NODE=568
## Imag_BG 226 wide holds a text of 165.
const BUBBLE_HEIGHT=46.0
const BUBBLE_SIDES=61.0
const EMOTICON=64.0
const STEP=0.1
const NAME_FONT=preload("res://assets/fonts/NotoSansKR.ttf")
const META="pvp_notice"
const WIDE="pvp_bubble_width"
## The banner's node lies left of its origin: the design frame's right edge,
## under the top menu (TWILIGHT 추정, no scene places it).
const BANNER_DOWN=150.0
static var _kept: RefCounted
static var _kept_for: int=0
var speaker: WeakRef
var _last: Vector2
var _lift: float=0.0
var _clock: float=0.0
var _seconds: float=3.0
var _sprite: Sprite2D
var _files: Array=[]
var _delay: float=0.1
var _frame: int=-1
var bubble: Node2D
## Width and height of what shows, in design units above the anchor point.
var _extent: Vector2=Vector2(EMOTICON,0.0)

static func _pack_of(world: Node) -> RefCounted:
	var hud: Object=world.get("hud")
	var controller: Variant=hud.get("original_main_ui_controller") if hud!=null else null
	return controller.get("_pack") if is_instance_valid(controller) else null

static func _records(pack: RefCounted) -> RefCounted:
	if pack==null or _kept_for==pack.get_instance_id():return _kept if pack!=null else null
	_kept_for=pack.get_instance_id()
	_kept=ExtendedPack.over(pack,SPANS) if pack.get("manifest_sha256")!=null else null
	return _kept

## Shows `said` ({"text","emoticon"}) over `who`; a newer message replaces his
## older one. Null when neither part can be drawn.
static func say(world: Node, who: Node2D, said: Dictionary) -> Node2D:
	var old: Variant=who.get_meta(META) if who.has_meta(META) else null
	if is_instance_valid(old):old.queue_free()
	var notice: Node2D=load("res://scripts/ui/original_ui/source_pvp_notice.gd").new()
	if not notice._build(world,said):
		notice.free()
		return null
	notice.speaker=weakref(who)
	notice._lift=_names_height(world,who)
	who.set_meta(META,notice)
	world.add_child(notice)
	notice._place()
	notice._stand_clear(world)
	return notice

## Two who stand side by side speak one above the other: the newer message goes
## over an older one it would cover (TWILIGHT 추정).
func _stand_clear(world: Node) -> void:
	var others: Array=world.get_children().filter(func(node: Node) -> bool:return node!=self and node.get_script()==get_script() and not node.is_queued_for_deletion())
	others.sort_custom(func(a: Node2D, b: Node2D) -> bool:return a.global_position.y>b.global_position.y)
	for other: Node2D in others:
		var mine: Rect2=_area()
		var theirs: Rect2=other._area()
		if not mine.intersects(theirs):continue
		_lift+=mine.end.y-theirs.position.y
		_place()

func _area() -> Rect2:
	return Rect2(global_position-Vector2(_extent.x*0.5,_extent.y)*scale,_extent*scale)

func _build(world: Node, said: Dictionary) -> bool:
	name="PvpMessage"
	OVERHEAD.lift(self)
	var top: float=0.0
	var text: String=str(said.get("text",""))
	if not text.is_empty():
		bubble=_bubble(_records(_pack_of(world)),text)
		if bubble!=null:
			add_child(bubble)
			top=BUBBLE_HEIGHT
			_extent.x=maxf(EMOTICON,bubble.get_meta(WIDE))
	var emoticon: Dictionary=said.get("emoticon",{})
	_files=emoticon.get("files",[])
	_delay=float(emoticon.get("delay",0.1))
	if not _files.is_empty():
		_sprite=Sprite2D.new()
		_sprite.position=Vector2(0.0,-top-EMOTICON*0.5)
		add_child(_sprite)
		_show_frame(0)
	if bubble==null and (_sprite==null or _sprite.texture==null):return false
	_extent.y=top+(EMOTICON if _sprite!=null else 0.0)
	_seconds=SOURCE.seconds()
	var timer:=Timer.new()
	timer.wait_time=STEP
	timer.autostart=true
	timer.timeout.connect(_step)
	add_child(timer)
	return true

func _show_frame(index: int) -> void:
	if index==_frame:return
	_frame=index
	var info: Dictionary=SOURCE.picture(_files[index])
	if info.get("ok",false) and info.get("texture") is Texture2D:_sprite.texture=info.texture

static func _bubble(pack: RefCounted, text: String) -> Node2D:
	if pack==null:return null
	var kit:=Kit.new()
	kit._pack=pack
	var tree: Dictionary=pack._extra[BUBBLE].nodeTree
	var words: Dictionary=Kit.Scene._node_at_offset(tree,TEXT_NODE).options
	var back: Dictionary=Kit.Scene._node_at_offset(tree,BG_NODE).options
	var font: FontFile=pack.font(words.fontResource)
	if font==null:return null
	# The client sizes the bubble to its text; the record's size is its smallest.
	var wide: float=maxf(165.0,ceilf(font.get_string_size(text,HORIZONTAL_ALIGNMENT_LEFT,-1,int(words.fontSize)).x)+4.0)
	words.widgetOptions.size=[wide,17.0]
	words.widgetOptions.position=[(wide+BUBBLE_SIDES)*0.5,16.0]
	words.hAlignment=1
	back.widgetOptions.size=[wide+BUBBLE_SIDES,BUBBLE_HEIGHT]
	back.scale9Size=[wide+BUBBLE_SIDES,BUBBLE_HEIGHT]
	var built: Dictionary=kit._scene_of(BUBBLE,{"Imag_BG/Text_NameCard":{"role":"source_text","text":text}},{})
	if not built.get("ok",false):return null
	built.scene.set_meta(WIDE,wide+BUBBLE_SIDES)
	return built.scene

## Where the message starts: over the head and the names that stand on it.
static func _names_height(world: Node, who: Node2D) -> float:
	if who.get("overhead_head")!=null:
		# A fallen AI user has no name card any more.
		return -float(who.overhead_head)+(0.0 if who.get("dead")==true else OVERHEAD.name_step()*2.0*FIELD_CAMERA.text_scale())
	var head: float=OVERHEAD.head_y(who,who.get("original_source_preview"))
	var steps: float=0.0
	for card: String in ["player_name_card","player_clan_card","title_badge"]:
		var label: Variant=world.get(card)
		if is_instance_valid(label) and label.visible:steps+=OVERHEAD.name_step()
	return (72.0 if is_nan(head) else -head)+steps*FIELD_CAMERA.text_scale()

func _place() -> void:
	var who: Variant=speaker.get_ref()
	if is_instance_valid(who) and who.is_inside_tree():_last=who.global_position
	global_position=_last+Vector2(0.0,-_lift)
	scale=Vector2.ONE*OVERHEAD.px(1.0)*FIELD_CAMERA.text_scale()

func _step() -> void:
	_clock+=STEP
	if _clock>=_seconds-0.001:
		queue_free()
		return
	_place()
	if _sprite!=null:_show_frame(int(_clock/_delay+0.001)%_files.size())

## A name with glyphs the original font lacks is drawn in the game's own font,
## whose line is higher than some original boxes. A box centred on its text
## then keeps no whole line and the name drops by half a line; here it is
## centred on the line itself.
static func settle_names(node: Node) -> void:
	if node.has_meta("source_text"):
		var label: Node2D=node.get_meta("source_text")
		var options: Dictionary=label.original_options
		if label.original_font==NAME_FONT and label.source_lines.size()==1 and not label._adapts_to_text() and int(options.get("vAlignment",0))==1:
			var over: float=label.source_line_height()-label.original_size.y
			if over>0.0:label.position.y=-label.source_line_height()*0.5
	for child: Node in node.get_children():settle_names(child)

## --- 조롱 banner ---------------------------------------------------------------

## The banner of the killer's side (clip Fx_Start_Ally, authored hidden: the
## client shows the side it plays) with `line`; null
## without its scene.
static func banner(world: Node, line: String) -> Node2D:
	var pack: RefCounted=_pack_of(world)
	if pack==null or not pack.manifest.get("scenes",{}).has(BANNER):return null
	var controller: Node=world.hud.original_main_ui_controller
	var host: Variant=controller.get("_coordinates")
	if not is_instance_valid(host):return null
	var old: Node=host.get_node_or_null("PvpMockeryBanner")
	if old!=null:
		old.name="PvpMockeryBannerDone"
		old.queue_free()
	var kit:=Kit.new()
	kit._pack=pack
	var built: Dictionary=kit._scene_with_clip(BANNER,{"Fx_Pvp_Provoke_Enemy":{"exclude":true},"Fx_Pvp_Provoke_Ally":{"visible":true},"Fx_Pvp_Provoke_Ally/Label":{"role":"source_text","text":line}},{},"","Fx_Start_Ally")
	if not built.get("ok",false):return null
	var scene: Node2D=built.scene
	scene.name="PvpMockeryBanner"
	scene.z_index=170
	settle_names(scene)
	host.add_child(scene)
	var frame: Transform2D=host.get_global_transform_with_canvas().affine_inverse()
	var corner: Vector2=frame*Vector2(host.get_viewport_rect().size.x,0.0)
	scene.position=corner+Vector2(0.0,BANNER_DOWN)
	if not scene.play("Fx_Start_Ally",false).get("ok",false):
		scene.free()
		return null
	scene.clip_finished.connect(func(_clip: String) -> void:scene.queue_free())
	return scene
