extends "res://scripts/ui/original_ui/source_main_window_kit.gd"
## The original 523 오림의 흔적 hero popup (Mission_Dungeon_TracesOrim_Character,
## "오림을 추적할 캐릭터를 선택해주세요."): one Mission_Dungeon_TracesOrim_Btn card
## per hero in a horizontal list, 확인 / 취소, and the hero's story
## (Mission_Popup_StoryOrim) from the card's own button. Opened by the 던전
## window's 오림 page; it only returns the chosen card's id.
## - The three scenes are not in the main UI pack. Their decoded records are
##   read by exact span and hash from the installed complete UI manifest, as
##   source_main_compose_probability_window does. Without it: not configured,
##   and the page keeps its own step through the heroes.
## - The cards are orim523_entry.cards() (one switch there makes the original
##   five-card list with its drawn 히든 캐릭터).
## - A picture the installed packs lack is left out; its card stays.
## 미확인 (the client code is not in the data): that a card tap only selects,
## and the clip order (Fx_Select once, then Fx_Loop).
const Records=preload("res://scripts/ui/original_ui/source_selected_scene_records.gd")
const Entry=preload("res://scripts/orim523/orim523_entry.gd")
const Pictures=preload("res://scripts/ui/original_ui/source_orim_pictures.gd")
const Wrap=preload("res://scripts/ui/original_ui/source_text_wrap.gd")
const ROOT="UI/Mission/Mission_Dungeon_TracesOrim_Character.csb"
const CARD="UI/Mission/Mission_Dungeon_TracesOrim_Btn.csb"
const STORY="UI/Mission/Mission_Popup_StoryOrim.csb"
## member -> [byte offset, length, SHA-256] in the complete manifest.
const SPANS: Dictionary={
	CARD:[133453430,117216,"0126f6c63b7215ef466c35cec5875432795ed49bd0f3a3932fd9dbc02f51fd41"],
	ROOT:[133570701,136621,"c5600316519b14e6be27160fea04a8f166914ca5486f9eb8f41fe48c0c71f74c"],
	STORY:[133707364,35912,"9de476b109f875130831e70723e8d276d8e95ffb68bb76feacbabeac28853d47"],
}
## The cards' Sp_Character and Sp_Icon (Btn_Normal, Btn_Select).
const SLOTS: Dictionary={CARD:[15460,12176,8016,4888]}
const LIST="Nd_OrimCharacter/ListView"
const YES="Nd_OrimCharacter/Btn_Yes"
const SIDES: Array[String]=["Btn_Normal","Btn_Select"]
## A picture of the cards no phone pack holds: without the file these nodes stay out.
const EDGE_PICTURE="UI/Effect/Common_Effect_texture/Fx_Slot_Mecro_Line.png"
const EDGE_NODES: Array[String]=["Btn_Normal/Nd_Card/Nd_SkillInfo/Nd_Icon/Sp_FrameLine","Btn_Select/Nd_Card/Nd_SkillInfo/Nd_Icon/Sp_FrameLine","Btn_Select/Fx_CardSelect/Image_1"]
## Over the 던전 window (150), as the original help popups.
const Z_INDEX: int=160
const STORY_LABEL="Nd_Popup_Story/ScrollView/Label_Story"
const STORY_SCROLL="Nd_Popup_Story/ScrollView"
var chosen: int=0
## Card id of the story on screen (0: none).
var story: int=0
var cards: Array[Dictionary]=[]
var _done: Callable
var _card_scenes: Array[Node2D]=[]
var _card_outs: Array[Dictionary]=[]
var _story_scene: Node2D
var _story_out: Dictionary={}
var _story_view: Dictionary={}

func required_members() -> Array[String]:
	return [ROOT,CARD,STORY]

func _root_member() -> String:
	return ROOT

func configure(pack: RefCounted, hud_node: Node) -> Dictionary:
	var found: Dictionary=super.configure(pack,hud_node) if pack!=null else {}
	if found.get("ok",false):return found
	var installed: RefCounted=Records.selected(pack,SPANS,SLOTS)
	return super.configure(installed,hud_node) if installed!=null else _fail("source_orim_character_not_in_pack")

## `selected`: the card id marked at first (0: none). `done` gets the id 확인
## returns; 취소 and the back key change nothing.
func open(parent: Node, selected: int, done: Callable) -> Dictionary:
	close()
	cards=Entry.cards()
	if cards.is_empty():return _fail("source_orim_character_rows_empty")
	chosen=selected if not Entry.card(selected).is_empty() else 0
	_done=done
	return open_window(parent)

func _spec() -> Dictionary:
	return {
		"Mission_Popup_StoryOrim_Layout":{"exclude":true},
		YES:{"activate":Callable(self,"_confirm"),"displaystate":chosen>0},
		YES+"/Normal":{"visible":chosen>0},
		YES+"/Disabled":{"visible":chosen<=0},
		"Nd_OrimCharacter/Btn_Cancel":{"activate":Callable(self,"_close_requested")},
	}

func _card_spec(entry: Dictionary) -> Dictionary:
	var id: int=int(entry.id)
	var spec: Dictionary={"Panel_Orim/Btn_Story":{"activate":Callable(self,"_open_story").bind(id)}}
	for side: String in SIDES:
		var name: Dictionary={"role":"source_text","text":str(entry.name)}
		if not (entry.rgb as Array).is_empty():name["color"]=entry.rgb
		spec[side]={"visible":(side=="Btn_Select")==(id==chosen),"activate":Callable(self,"_choose").bind(id)}
		spec[side+"/Nd_Card/Label_ChracterName"]=name
		spec[side+"/Nd_Card/Nd_SkillInfo/Label_SkilInfo"]={"role":"source_text","text":str(entry.effect)}
		spec[side+"/Nd_Card/Sp_RandomMark"]={"visible":bool(entry.drawn)}
	if not _pack.manifest.get("files",{}).has(EDGE_PICTURE):
		for node: String in EDGE_NODES:spec[node]={"exclude":true}
	return spec

func _fill(root: Node2D, out: Dictionary) -> Dictionary:
	_guard(root)
	var rows: Array=[]
	for entry: Dictionary in cards:rows.append({"member":CARD,"spec":_card_spec(entry)})
	var filled: Dictionary=_fill_list(root,out,LIST,rows,NAN,true)
	if not filled.get("ok",false):return filled
	_card_scenes.assign(filled.scenes)
	_card_outs.assign(filled.outs)
	var pictures: int=0
	for i: int in cards.size():
		var picture: Dictionary=Pictures.ui_image(_pack,int(cards[i].picture))
		var icon: Dictionary=Pictures.ui_image(_pack,int(cards[i].icon))
		for side: String in SIDES:
			for part: Array in [["/Nd_Card/Sp_Character",picture],["/Nd_Card/Nd_SkillInfo/Nd_Icon/Sp_Icon",icon]]:
				if not part[1].get("texture") is Texture2D:continue
				var node: Dictionary=_locate(_card_scenes[i],_card_outs[i],side+str(part[0]))
				if node.get("ok",false) and Pictures.show(node.player,int(node.offset),part[1]):pictures+=1
	return {"ok":true,"cards":cards.size(),"pictures":pictures}

## Every press outside the popup's own controls ends here.
static func _guard(root: Node2D) -> void:
	var guard:=Control.new()
	guard.name="OrimPopupGuard"
	guard.position=Vector2(-4000.0,-4000.0)
	guard.size=Vector2(8000.0,8000.0)
	guard.mouse_filter=Control.MOUSE_FILTER_STOP
	root.add_child(guard)
	root.move_child(guard,0)

func _stage() -> Dictionary:
	_close_story()
	var opening: bool=not is_open()
	var result: Dictionary=super._stage()
	if not result.get("ok",false) or not is_open():return result
	_scene.z_index=Z_INDEX
	# The popup rests on the end of its opening clip.
	if _scene.play("Popup_On",false).get("ok",false) and not opening:_scene.seek_frame(95.0)
	for i: int in cards.size():
		if int(cards[i].id)==chosen:
			_card_scenes[i].play("Fx_Loop",true)
			_show_card(i)
	return result

## Scrolls the list so that card `i` is wholly inside.
func _show_card(i: int) -> void:
	for key: String in _scrolls:
		var size: Vector2=_row_geometry(CARD).size
		var pitch: float=size.x+float(_node_options(_out,LIST).get("itemMargin",0))
		var view: float=_node_size(_out,LIST).x
		_scroll_to(key,clampf(float(_scrolls[key].value),view-size.x-pitch*float(i),-pitch*float(i)))

func _choose(id: int) -> Dictionary:
	if _dragged() or id==chosen:return {"ok":true,"ignored":true}
	var before: int=chosen
	chosen=id
	for i: int in cards.size():
		if int(cards[i].id) not in [before,id]:continue
		var on: bool=int(cards[i].id)==id
		for side: String in SIDES:
			var node: Dictionary=_locate(_card_scenes[i],_card_outs[i],side)
			if not node.get("ok",false) or not node.player.set_bound_visible(node.offset,(side=="Btn_Select")==on).get("ok",false):return _stage()
		if on:_play_selected(_card_scenes[i])
		else:_card_scenes[i].stop()
	var yes: Dictionary=_locate(_scene,_out,YES)
	if yes.get("ok",false):yes.player.set_bound_displaystate(yes.offset,true)
	for part: Array in [["/Normal",true],["/Disabled",false]]:
		var node: Dictionary=_locate(_scene,_out,YES+str(part[0]))
		if node.get("ok",false):node.player.set_bound_visible(node.offset,bool(part[1]))
	return {"ok":true,"chosen":id}

## Fx_Select once, then the card's own loop.
static func _play_selected(card: Node2D) -> void:
	var loop:=func(clip: String) -> void:
		if clip=="Fx_Select":card.play("Fx_Loop",true)
	if card.play("Fx_Select",false).get("ok",false):card.clip_finished.connect(loop,CONNECT_ONE_SHOT)

func _confirm() -> Dictionary:
	if chosen<=0:
		_message(Entry.text(51982))
		return {"ok":true,"hero_required":true}
	var picked: int=chosen
	var done: Callable=_done
	close()
	if done.is_valid():done.call(picked)
	return {"ok":true,"chosen":picked}

## --- Story ---------------------------------------------------------------------

func _open_story(id: int) -> Dictionary:
	if _dragged():return {"ok":true,"ignored_after_drag":true}
	var entry: Dictionary=Entry.card(id)
	if entry.is_empty() or str(entry.story).is_empty() or not is_open():return _fail("source_orim_story_missing")
	_close_story()
	var out: Dictionary={}
	var trees: Variant=_stage_trees
	if trees==null:_stage_trees=_window_trees()
	var title: Dictionary={"role":"source_text","text":str(entry.name)}
	if not (entry.rgb as Array).is_empty():title["color"]=entry.rgb
	var built: Dictionary=_scene_of(STORY,{
		"Btn_Cancel":{"activate":Callable(self,"_close_story")},
		"Nd_Popup_Story/Label_Title":title,
		"Nd_Popup_Story/Label_SubTitle":{"role":"source_text","text":str(entry.subtitle)},
		# Filled below: the story is taller than its authored sample's box.
		STORY_LABEL:{"role":"source_text","text":""},
		STORY_SCROLL:{"role":"source_scroll","input":Callable(self,"_story_input")},
		# The client's popup glints: two ProjectNodes without a file.
		"Fx_Popup_LeftUp":{"exclude":true},"Fx_Popup_RightBottom":{"exclude":true},
	},out)
	_stage_trees=trees
	if not built.get("ok",false):return built
	var next: Node2D=built.scene
	var written: Dictionary=_write_story(next,out,str(entry.story))
	if not written.get("ok",false):
		next.free()
		return written
	_guard(next)
	# Beside the popup, not in it: its blended nodes read what is drawn below.
	next.position=_root_position()
	_scene.get_parent().add_child(next)
	next.z_index=Z_INDEX+1
	_story_scene=next
	_story_out=out
	story=id
	next.play("Popup_On",false)
	# The full-screen 취소 button lies under the text: its finger scrolls too.
	var cancel: Dictionary=_locate(next,out,"Btn_Cancel")
	var node: Variant=next.source_nodes.get(cancel.offset) if cancel.get("ok",false) else null
	if node is Node and (node as Node).has_meta("source_button"):(node as Node).get_meta("source_button").set_meta(Router.DRAG_META,Callable(self,"_story_input"))
	return {"ok":true,"story":id,"lines":written.lines}

## The whole story in the label's own font, size and column, from its authored
## top; the scroll's content is as tall as the text needs.
func _write_story(root: Node2D, out: Dictionary, body: String) -> Dictionary:
	var located: Dictionary=_locate(root,out,STORY_LABEL)
	var scroll: Dictionary=_locate(root,out,STORY_SCROLL)
	if not located.get("ok",false) or not scroll.get("ok",false):return _fail("source_orim_story_text_missing")
	var node: Node2D=located.player.source_nodes[located.offset]
	var label: Node2D=node.get_meta("source_text")
	var options: Dictionary=label.original_options.duplicate(true)
	var authored: Vector2=label.original_size
	var wrapped: Dictionary=Wrap.flow_lines(label.original_font,body,int(options.fontSize),authored.x)
	if not wrapped.get("ok",false):return wrapped
	var lines: PackedStringArray=wrapped.lines
	var height: float=maxf(authored.y,label.source_line_height()*float(lines.size()))
	options.text="\n".join(lines)
	var configured: Dictionary=label.configure(label.original_font,options,Vector2(authored.x,height))
	if not configured.get("ok",false):return configured
	# A source text's box is measured from its bottom (y up): keep its top.
	label.position.y+=height-authored.y
	var holder: Node2D=scroll.player.source_nodes[scroll.offset].get_meta("source_scroll")
	var view: float=_node_size(out,STORY_SCROLL).y
	var top: float=float(_node_options(out,STORY_LABEL).get("widgetOptions",{}).get("position",[0,0])[1])
	# Above the text the scroll keeps its authored inner margin.
	var below: float=maxf(0.0,holder.original_inner_size.y-top+height-view)
	_story_view={"content":holder.content,"top":holder.content.position.y,"min":-below,"value":0.0}
	return {"ok":true,"lines":lines.size()}

func _story_input(event: InputEvent) -> void:
	var content: Variant=_story_view.get("content")
	if not is_instance_valid(content):return
	var delta: float=0.0
	if event is InputEventScreenDrag:delta=event.relative.y
	elif event is InputEventMouseMotion and event.button_mask&MOUSE_BUTTON_MASK_LEFT:delta=event.relative.y
	if delta==0.0:return
	var scale_y: float=absf(content.get_global_transform_with_canvas().get_scale().y)
	if scale_y>0.0:delta/=scale_y
	_story_view.value=clampf(float(_story_view.value)+delta,float(_story_view.min),0.0)
	content.position.y=float(_story_view.top)+float(_story_view.value)

func story_is_open() -> bool:
	return is_instance_valid(_story_scene) and not _story_scene.is_queued_for_deletion()

func _close_story() -> Dictionary:
	story=0
	_story_view={}
	_story_out={}
	if is_instance_valid(_story_scene):
		_story_scene.hide()
		_story_scene.queue_free()
	_story_scene=null
	return {"ok":true,"closed":true}

func close() -> void:
	_close_story()
	_card_scenes.clear()
	_card_outs.clear()
	super.close()
	_done=Callable()

## The scene whose buttons take the next touch.
func input_scene() -> Node2D:
	if story_is_open():return _story_scene
	return _scene if is_open() else null

## 취소 and the back key: the story first, then this popup.
func _close_requested() -> Dictionary:
	if story_is_open():return _close_story()
	close()
	return {"ok":true,"closed":true}

## The binder only reads the authored rows, so every card can share them.
func _share_stage_records() -> bool:
	return true
