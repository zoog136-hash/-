extends "res://scripts/ui/original_ui/source_main_window_kit.gd"
## The original 에스카로스 랜드마크 popup (UI/FloatingUi/LandMark_Popup_Story):
## Label_Title the landmark's name, ListView/Label_Story its original story
## (EscarosLandmark.StoryDescID), 보상 받기 over the existing
## content523.examine_landmark, and its close button. 보상 받기 shows its
## normal state only when the landmark can be examined now (near and not yet
## examined today); its disabled state answers with the same claim, which
## refuses with the existing reason (shown by the page). The reward and the
## distance stay on the page's own landmark button (the popup has no node
## for them). Opened from the 요정 숲·영지 활동 page; the back key closes it
## first (back_key.gd).
const ROOT="UI/FloatingUi/LandMark_Popup_Story.csb"
const TEXT_WRAP=preload("res://scripts/ui/original_ui/source_text_wrap.gd")
const SOURCE_TEXT=preload("res://scripts/ui/original_ui/source_text.gd")
var landmark: Dictionary={}
var _examine: Callable=Callable()
## How many text blocks the story took (tests read it).
var story_blocks: int=0
var story_height: float=0.0

func required_members() -> Array[String]:
	return [ROOT]

func _root_member() -> String:
	return ROOT

func _spec() -> Dictionary:
	var ready: bool=bool(landmark.get("near",false)) and not bool(landmark.get("found",false))
	return {"Nd_LandMark/Label_Title":{"role":"source_text","text":str(landmark.get("name",""))},
		# The authored sample text first; _fill puts the whole story in.
		"Nd_LandMark/ListView/Label_Story":{"role":"source_text","text":""},
		"Nd_LandMark/Btn_Ok_Normal":{"visible":ready,"activate":Callable(self,"_claim")},
		"Nd_LandMark/Btn_Ok_Disabled":{"visible":not ready,"activate":Callable(self,"_claim")},
		"Nd_LandMark/Btn_Close":{"activate":Callable(self,"_close_requested")}}

## The layer over the workspace page that holds the popup: it draws above
## the page (the workspace window is z 150 in the same Root) and takes the taps the popup's own buttons
## do not, so nothing under the popup is pressed while it is open.
var _layer: Control=null

## `host`: the HUD's Root control; `coordinates`: the original HUD's source
## coordinate node (its design-space transform); `view`: one
## content523.landmarks_view row plus its model story; `examine`: called with
## the landmark id, returns the claim's result.
## `cover`: the page window under the popup. The original popup is a
## floating one over the field (its frame is see-through): the page is faded
## out while it is open and comes back when it closes.
var _cover: WeakRef=null
var _cover_alpha: float=1.0

func open(host: Control, coordinates: Node2D, view: Dictionary, examine: Callable, cover: CanvasItem=null) -> Dictionary:
	landmark=view.duplicate(true)
	_examine=examine
	close()
	if is_instance_valid(cover):
		_cover=weakref(cover)
		_cover_alpha=cover.modulate.a
		cover.modulate.a=0.0
	_layer=Control.new()
	_layer.name="Escaros523LandmarkPopupLayer"
	_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_layer.mouse_filter=Control.MOUSE_FILTER_STOP
	# A sibling of the workspace window (z 150) in the HUD's Root.
	_layer.z_index=260
	host.add_child(_layer)
	var holder:=Node2D.new()
	holder.name="SourceCoordinates"
	_layer.add_child(holder)
	holder.global_transform=coordinates.get_global_transform()
	var opened: Dictionary=open_window(holder)
	if not opened.get("ok",false):
		close()
		return opened
	# The authored frame starts see-through; its own opening clip fades it in.
	if _scene.has_method("play"):_scene.play("Popup_On",false)
	return opened

func close() -> void:
	super.close()
	if is_instance_valid(_layer):
		_layer.hide()
		_layer.queue_free()
	_layer=null
	var cover: Variant=_cover.get_ref() if _cover!=null else null
	if is_instance_valid(cover):(cover as CanvasItem).modulate.a=_cover_alpha
	_cover=null

## The story wrapped the way Cocos wraps Label_Story, in blocks of the
## authored text node's own height stacked in the ListView, which scrolls
## (the client's text grows inside its ListView; a source text node has a
## fixed size, so each further block is a copy of that text right under the
## previous block's last line).
func _fill(root: Node2D, out: Dictionary) -> Dictionary:
	var located: Dictionary=_locate(root,out,"Label_Story")
	if not located.get("ok",false):return located
	var node: Node2D=located.player.source_nodes.get(located.offset)
	var label: Variant=node.get_meta("source_text") if is_instance_valid(node) and node.has_meta("source_text") else null
	if label==null:return _fail("landmark_story_text_missing")
	var options: Dictionary=label.original_options
	var font_size: int=int(options.get("fontSize",0))
	var size: Vector2=label.original_size
	var wrapped: Dictionary=TEXT_WRAP.lines(label.original_font,str(landmark.get("story","")).replace("\r\n","\n"),font_size,size.x)
	if not wrapped.get("ok",false):return wrapped
	# The authored text's own line pitch (its outline and line spacing).
	var spacing: float=float(options.get("_line_spacing",0.0))
	var pitch: float=float(label.source_line_height())+spacing
	var per_block: int=maxi(1,floori((size.y+spacing)/pitch))
	var lines: PackedStringArray=wrapped.lines
	var blocks: Array[String]=[]
	for first: int in range(0,lines.size(),per_block):blocks.append("\n".join(lines.slice(first,first+per_block)))
	if blocks.is_empty():blocks.append("")
	var plain: Dictionary=options.duplicate(true)
	plain["_cocos_wrap"]=false
	var original: Node2D=label as Node2D
	var first_block: Dictionary=plain.duplicate(true)
	first_block.text=blocks[0]
	var done: Dictionary=label.configure(label.original_font,first_block,size)
	if not done.get("ok",false):return done
	var shown: Array=label.line_placements()
	if shown.size()!=blocks[0].split("\n").size():return _fail("landmark_story_block_lines_dropped")
	# Baselines in the authored text's space (a source text draws its box
	# above its origin, Cocos-style). Each further block is a copy of the
	# authored text whose first line sits one pitch under the previous
	# block's last line, so the blocks read as one text.
	var last_baseline: float=float(shown[-1].y) if not shown.is_empty() else -size.y
	var bottom: float=0.0
	for index: int in range(1,blocks.size()):
		var block: Dictionary=plain.duplicate(true)
		block.text=blocks[index]
		block["vAlignment"]=0
		var count: int=blocks[index].split("\n").size()
		var target: Node2D=SOURCE_TEXT.new()
		target.name="OriginalTextContinued%d"%index
		# A child of the authored text: it takes the text's colour and the
		# popup's opening fade exactly as the authored lines do.
		target.self_modulate=original.self_modulate
		target.material=original.material
		target.use_parent_material=original.use_parent_material
		target.texture_filter=original.texture_filter
		original.add_child(target)
		done=target.configure(label.original_font,block,Vector2(size.x,pitch*count-spacing))
		if not done.get("ok",false):return done
		var own: Array=target.call("line_placements")
		if own.size()!=count:return _fail("landmark_story_block_lines_dropped")
		target.position=Vector2(0.0,last_baseline+pitch-float(own[0].y))
		last_baseline+=pitch*float(count)
		# The last line's bottom: its box's bottom edge is the origin.
		bottom=last_baseline-float(own[-1].y)
	story_blocks=blocks.size()
	var list: Dictionary=_list(root,out,"ListView")
	if list.get("ok",false):
		# From the authored box's top to the last line's bottom.
		var used: float=size.y+(bottom if blocks.size()>1 else 0.0)
		story_height=used
		_scrolls[str(list.key)]={"content":list.content,"min":minf(0.0,(list.size as Vector2).y-used),"value":0.0}
	return {"ok":true,"blocks":blocks.size()}

func _claim() -> Dictionary:
	if not _examine.is_valid():return {"ok":false}
	var result: Variant=_examine.call(int(landmark.get("id",0)))
	if result is Dictionary and (result as Dictionary).get("ok",false):close()
	return result if result is Dictionary else {"ok":false}
