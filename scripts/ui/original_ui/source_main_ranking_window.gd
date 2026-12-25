extends "res://scripts/ui/original_ui/source_main_window_kit.gd"
## The original 523 랭킹 window (RankingScene / Ranking_All) over the daily
## experience ranking of the player and the AI users (ai_users/exp_ranking.gd).
## - Server tab: one Ranking_List_Character per rank with the change since the
##   refresh before, and four 랭킹 혜택 slots with the On or Off picture of
##   RankBonusSetView. A touched slot opens Ranking_HelpBox with its text.
## - Class picker: 클래스 전체 (server ranks) and the thirteen class boards. A
##   class board has two benefits, so its rows have two slots.
## - Without a ranking yet: the notice of the scene's world tab.
## Left out: the 월드 and 마스터 tabs (this game has no other server), Btn_Sort
## (friend and clan filters), the row menu (whisper) and clan emblems.
## The scenes are outside the main UI index: their records are read by exact
## span and hash from the installed complete UI manifest.
const ExtendedPack=preload("res://scripts/ui/original_ui/source_extended_scene_pack.gd")
const Pictures=preload("res://scripts/ui/original_ui/source_orim_pictures.gd")
const BOOK=preload("res://scripts/ui/original_ui/source_main_pvp_book_window.gd")
const BLEND=preload("res://scripts/ui/original_ui/source_blend.gd")
const MATERIAL=preload("res://scripts/ui/original_ui/source_material.gd")
const CLASS_FILTER=preload("res://scripts/ui/original_ui/source_class_filter.gd")
const SOURCE=preload("res://scripts/ai_users/exp_rank_source523.gd")
const RANKING=preload("res://scripts/ai_users/exp_ranking.gd")
const ROOT="UI/RankingScene.csb"
const ALL="UI/Ranking/Ranking_All.csb"
const TAB="UI/Ranking/Ranking_Tab_Character.csb"
const TAB_WORLD="UI/Ranking/Ranking_Tab_WorldMaster.csb"
const ROW="UI/Ranking/Ranking_List_Character.csb"
const CLASS_ROW="UI/Ranking/Ranking_List_Btn_Class.csb"
const HELP="UI/Ranking/Ranking_HelpBox.csb"
## member -> [byte offset, length, SHA-256] in the complete manifest.
const SPANS: Dictionary={
	ROOT:[149817039,2577,"dec16691bcfb86ecb860aa229869874d08edf828e38976b55ce05592c6485853"],
	ALL:[149522812,62665,"e7860b71bd0022222803590a2081921612ff2cc79a4fe253d45f191130694cc1"],
	TAB:[149585517,38787,"466974499b2a4d6d504a6f3a7f1c52848895144e29aa19671c58905a987be411"],
	TAB_WORLD:[149624346,18885,"f0ecb2f42f0f434c448fb4aa5ef2cb33676d925a37c002f75bbad450506ac09f"],
	ROW:[149654929,79866,"58614ba8841d7acf76c142427073561324010a4dfd54d9d0ecbf02e9062ad354"],
	CLASS_ROW:[149643272,11616,"bb5dfed93a538ddab6f36e24abec96854aa23c7ca2f49c34c0daa93308cd106d"],
	HELP:[132806156,7608,"536fa7c202a6de9c38d2cc761b5a1376e13b3870d3c7d5bcd2d812f3e3e68d59"]}
## Btn_Slot_1..4/Image of a row: set by asset ID (MainImg/RankingBoard_*).
const SLOT_NODES: Array=[11112,10204,9300,8396]
const A="Ranking_All_Layout/"
const LIST=A+"Ranking_Tab_Character/Nd_Tab_Character/ListView_Character"
const CLASS_LIST=A+"Ranking_Tab_Character/Nd_Tab_Character/Nd_ClassButton/ListView_ButtonSet"
## The gold line left of 클래스 선택: flipX about its own anchor (0,0.5), a Cocos
## widget's mirror, so it runs away from the title and takes its diamond along.
const TITLE_DECO_L=A+"Ranking_Tab_Character/Nd_Tab_Character/Nd_ClassButton/Nd_Base/Img_TitleDeco1"
const NOTICE=A+"Ranking_Tab_WorldMaster/Nd_Tab_WorldMaster/"
## UIStaticTextData_Korean RANKING_ALL\LABEL_NOTICE_1 and UITextData_Korean 31984.
const LEFT_TEXT="남은시간 : %02d일 %02d시간 %02d분"
const EVERY_CLASS="클래스 전체"
## Ranking_All/Ranking_HelpBox stands here.
const HELP_AT=Vector2(-280.0,0.0)
## The shown board: 0 the server, else an original ClassID.
var class_id: int=0
var _shown: Array=[]
var _bound: Dictionary={}
var _list_key: String=""
## class id -> {scene, out, spec} of its picker button.
var _classes: Dictionary={}
## The open slot help {scene, out, spec}, {} while closed.
var _help: Dictionary={}
var _timer: Timer
## Row scenes built since the script started (a scroll or a class builds none).
var built_rows: int=0
var _cache=preload("res://scripts/ui/original_ui/source_window_cache_floor.gd").new()
var last_release: Dictionary={}

func required_members() -> Array[String]:
	return [ROOT,ALL,TAB,TAB_WORLD,ROW,CLASS_ROW,HELP]

func _root_member() -> String:
	return ROOT

## RankingScene is laid out on the 1200x675 design frame.
func _root_position() -> Vector2:
	return Vector2.ZERO

func _share_stage_records() -> bool:
	return true

func configure(pack: RefCounted, hud_node: Node) -> Dictionary:
	# Only a pinned pack can name records outside its index.
	var wide: RefCounted=ExtendedPack.over(pack,SPANS) if pack.get("manifest_sha256")!=null else null
	if wide==null:return _fail("source_window_member_missing")
	var external: Dictionary=wide.manifest.get("externally_bound_texture_nodes",{}).duplicate()
	external[ROW]=SLOT_NODES
	wide.manifest["externally_bound_texture_nodes"]=external
	return super.configure(wide,hud_node)

func _state() -> Object:
	var owner: Object=world()
	var users: Variant=owner.get("ai_users") if owner!=null else null
	return users.get("state") if users is Object else null

func _ranking() -> RefCounted:
	return _state().exp_ranking

func open(parent: Node) -> Dictionary:
	if _state()==null or not _ranking().available():return _fail("source_ranking_window_ranking_unavailable")
	class_id=0
	if not is_open():_cache.remember(_pack)
	return open_window(parent)

## Closing returns what the window added to the shared UI caches.
func close() -> void:
	var was_open: bool=is_open()
	super.close()
	_help={}
	_classes={}
	_list_key=""
	_bound={}
	if was_open:last_release=_cache.release(_pack)

## --- Spec -----------------------------------------------------------------------

func _spec() -> Dictionary:
	var spec: Dictionary={}
	_shown=_mark()
	var character: String=A+"Ranking_Tab_Character/Nd_Tab_Character/"
	spec[A+"FullFrameType_A/Img_bg1"]={"role":"consume"}
	spec[A+"Nd_TopMenu/Btn_Close"]={"activate":Callable(self,"_close_requested")}
	spec[A+"Nd_TabMenu/Btn_Server_On"]={"visible":true}
	for name: String in ["Server_Off","World_On","World_Off","Master_On","Master_Off"]:spec[A+"Nd_TabMenu/Btn_"+name]={"exclude":true}
	spec[A+"Ranking_HelpBox"]={"exclude":true}
	spec[character+"Btn_Sort"]={"exclude":true}
	spec[A+"Label_Notice_1"]={"role":"source_text","text":_left_text()}
	# The server tab has no notice of its own.
	spec[A+"Ranking_Tab_WorldMaster"]={"visible":_ranking().order.is_empty()}
	for name: String in ["Nd_TitleBar","Bg","ListView_WorldMaster","Label_Notice_WorldMaster"]:spec[NOTICE+name]={"exclude":true}
	spec[NOTICE+"Label_Notice"]={"visible":true}
	_bound=spec
	return spec

func _left_text() -> String:
	var now: int=_state().now()
	# A part of a minute counts, so the last one is not shown as 00분.
	var minutes: int=ceili(float(_ranking().next_refresh(now)-now)/60.0)
	return LEFT_TEXT % [minutes/1440,(minutes/60)%24,minutes%60]

## --- Fill -----------------------------------------------------------------------

func _fill(root: Node2D, out: Dictionary) -> Dictionary:
	_help={}
	_classes={}
	_list_key=""
	_mirror(root,out,TITLE_DECO_L)
	var picker: Dictionary=_fill_classes(root,out)
	if not picker.get("ok",false):return picker
	_timer=Timer.new()
	_timer.autostart=true
	_timer.timeout.connect(_tick)
	root.add_child(_timer)
	return _fill_rows(root,out,_ranking().board(class_id))

## The shared renderer flips a picture inside its own box; the original widget
## flips by a negative scale around its anchor, its children with it.
func _mirror(root: Node2D, out: Dictionary, path: String) -> void:
	var located: Dictionary=_locate(root,out,path)
	var node: Variant=located.player.source_nodes.get(located.offset) if located.get("ok",false) else null
	if not is_instance_valid(node) or not node.has_meta("source_image"):return
	var picture: Control=node.get_meta("source_image")
	picture.scale.x=1.0
	picture.position.x=0.0
	node.scale.x=-absf(node.scale.x)

func _fill_classes(root: Node2D, out: Dictionary) -> Dictionary:
	var ids: Array=[0]
	for id: int in CLASS_FILTER.BUTTON_CLASS.values():
		if _ranking().rows().classes.has(id):ids.append(id)
	var filled: Dictionary=_fill_list(root,out,CLASS_LIST,ids.map(func(id: int) -> Dictionary:return {"member":CLASS_ROW,"spec":_class_spec(id)}))
	if not filled.get("ok",false):return filled
	for i: int in range(ids.size()):
		_classes[ids[i]]={"scene":filled.scenes[i],"out":filled.outs[i],"spec":_class_spec(ids[i])}
		for gray: bool in [false,true]:_class_picture(filled.scenes[i],filled.outs[i],"Panel/Btn_%s/Icon" % ("Off" if gray else "On"),ids[i],gray)
	return filled

func _class_spec(id: int) -> Dictionary:
	var name: String=EVERY_CLASS if id==0 else CLASS_FILTER.label(id)
	var spec: Dictionary={"Panel/Btn_On":{"visible":id==class_id},"Panel/Btn_Off":{"visible":id!=class_id,"activate":Callable(self,"_choose_class").bind(id)}}
	for side: String in ["On","Off"]:spec["Panel/Btn_%s/Label" % side]={"role":"source_text","text":name}
	return spec

## Atlas_Icon Icn_<class>_Off(_Gray).png on the authored class picture; hidden
## without a class.
func _class_picture(scene: Node2D, out: Dictionary, path: String, id: int, gray: bool) -> void:
	var located: Dictionary=_locate(scene,out,path)
	var node: Variant=located.player.source_nodes.get(located.offset) if located.get("ok",false) else null
	if not is_instance_valid(node):return
	var stem: Variant=CLASS_FILTER.BUTTON_CLASS.find_key(id)
	var texture: Texture2D=_pack.texture({"path":"Icn_%s_Off%s.png" % [stem,"_Gray" if gray else ""],"plistFile":"UI_Resource/Atlas_Icon.plist","resourceType":1},true) if stem!=null else null
	node.visible=texture!=null
	if texture==null:return
	# The picker's icon is a Sprite, a row's an ImageView.
	var sprite: bool=node.has_meta("source_sprite")
	var picture: CanvasItem=node.get_meta("source_sprite") if sprite else node.get_meta("source_image")
	picture.texture=texture
	picture.material=BLEND.material(texture,node.get_meta("source_blend")) if sprite else MATERIAL.original_default(texture)
	MATERIAL.bind_display(picture,node.get_meta("source_display_color",Color.WHITE))

## A mounted list keeps its row scenes: each takes the user who is now in its
## place, and only what differs is written.
func _fill_rows(root: Node2D, out: Dictionary, ids: Array, top: bool=false) -> Dictionary:
	if _list_key.is_empty():
		if ids.is_empty():return {"ok":true,"rows":0,"mounted":0}
		var listed: Dictionary=_virtual_list(root,out,LIST,ids,_row_geometry(ROW).size,_build_row)
		if not listed.get("ok",false):return listed
		for name: String in _scrolls:
			if name.ends_with("/"+LIST):_list_key=name
		return {"ok":true,"rows":ids.size(),"mounted":int(listed.get("mounted",0))}
	var view: Dictionary=_scrolls[_list_key]
	view.rows=ids
	view.count=ids.size()
	view.min=minf(0.0,view.size.y-view.count*view.pitch+(view.pitch-view.extent.y))
	view.prune=true
	var at: float=0.0 if top else clampf(view.value,view.min,0.0)
	# A row that cannot be written is built again by _mount_list_rows.
	for i: int in view.mounted.keys():
		if i>=ids.size() or _write_row(view.mounted[i],ids[i]):continue
		_drop(view.mounted[i])
		view.mounted.erase(i)
	var mounted: Dictionary=_mount_list_rows(_list_key,view,at)
	if not mounted.get("ok",false):return mounted
	_scroll_to(_list_key,at)
	return {"ok":true,"rows":ids.size(),"mounted":view.mounted.size()}

## A row that leaves the view is written for the one that enters it, instead of
## being freed and built again; one without a place waits hidden.
func _mount_list_rows(key: String, view: Dictionary, at: float) -> Dictionary:
	if view.mounted.is_empty() and not view.has("spare") or key!=_list_key:return super._mount_list_rows(key,view,at)
	var span: Vector2i=_list_span(view.count,at,view.size.y,view.pitch)
	var spare: Array=view.get_or_add("spare",[])
	for i: int in view.mounted.keys():
		if (i>=span.x and i<span.y) or i==view.held_line:continue
		# A row in the game's own font takes no other name (_write_row).
		if view.mounted[i].get_meta("ranking_row").fallback:_drop(view.mounted[i])
		else:spare.append(view.mounted[i])
		view.mounted.erase(i)
	for i: int in range(span.x,span.y):
		if view.mounted.has(i) or spare.is_empty():continue
		var scene: Node2D=spare.pop_back()
		if not _write_row(scene,view.rows[i]):
			_drop(scene)
			continue
		scene.position.y=_row_y(view,i)
		scene.show()
		view.mounted[i]=scene
	for scene: Node2D in spare:scene.hide()
	return super._mount_list_rows(key,view,at)

static func _drop(scene: Node2D) -> void:
	scene.hide()
	scene.queue_free()

## The place the list gives row `i`.
func _row_y(view: Dictionary, i: int) -> float:
	return -(view.size.y-view.extent.y-view.pitch*float(i)-_row_geometry(ROW).origin.y)

func _build_row(id: Variant, key: String) -> Dictionary:
	# The row's slots read its present user from `target`.
	var target: Dictionary={"id":id}
	built_rows+=1
	var cell: Dictionary={"target":target,"out":{},"spec":_row_spec(id,target),"pictures":{}}
	var built: Dictionary=_scene_of(ROW,cell.spec,cell.out,key)
	if not built.get("ok",false):return built
	built["origin"]=_row_geometry(ROW).origin
	cell["fallback"]=BOOK._fallback_font(built.scene,cell.out)
	built.scene.set_meta("ranking_row",cell)
	_row_pictures(built.scene,cell)
	return built

## False when the row has to be built again: a name with a glyph the original
## font lacks is drawn by the game's own font, chosen when the scene is built.
func _write_row(scene: Node2D, id: String) -> bool:
	var cell: Dictionary=scene.get_meta("ranking_row")
	var spec: Dictionary=_row_spec(id,cell.target)
	if cell.fallback and spec!=cell.spec:return false
	if not _apply_changed_bindings(scene,cell.out,cell.spec,spec):return false
	cell.target.id=id
	cell.spec=spec
	_row_pictures(scene,cell)
	return true

func _who(id: String) -> Dictionary:
	var owner: Object=world()
	if id==RANKING.PLAYER:
		var own: Variant=owner.get("clan523")
		return {"name":str(owner.get("character_display_name")),"clan":str(own.state.get("name","")) if own!=null and own.has_clan() else ""}
	var member: Dictionary=_state().member(id)
	return {"name":str(member.get("name","")),"clan":str(owner.ai_users.clan_display(str(member.get("clan",""))).get("name",""))}

func _row_spec(id: String, target: Dictionary) -> Dictionary:
	var ranking: RefCounted=_ranking()
	var board: bool=class_id>0
	var rank: int=ranking.rank(id,board)
	var previous: int=ranking.rank_before(id,board)
	var own: bool=id==RANKING.PLAYER
	var who: Dictionary=_who(id)
	var spec: Dictionary={"Panel/Btn_Open_Function":{"exclude":true},"Panel/Nd_Menu":{"exclude":true},"Panel/Bg":{"exclude":true},
		"Panel/ClassBtn_Slot_1":{"exclude":true},"Panel/ClassBtn_Slot_2":{"exclude":true},
		"Panel/Icon_New":{"visible":previous==0},"Panel/Icon_Rise":{"visible":previous>rank},"Panel/Icon_Drop":{"visible":previous>0 and previous<rank},"Panel/Icon_Keep":{"visible":previous==rank}}
	for part: String in ["Nd_Normal","Nd_MyInfo"]:
		var path: String="Panel/%s" % part
		spec[path]={"visible":own==(part=="Nd_MyInfo")}
		spec[path+"/Img_Clan"]={"visible":false}
		spec[path+"/Label_Clan"]={"role":"source_text","text":who.clan if not who.clan.is_empty() else "-"}
		spec[path+"/Label_Name"]={"role":"source_text","text":who.name}
		spec[path+"/Label_Ranking"]={"visible":rank>3,"role":"source_text","text":str(rank)}
	for n: int in range(1,4):spec["Panel/Img_Rank_0%d" % n]={"visible":rank==n}
	var slots: Array=ranking.slots(id,board)
	for n: int in range(SOURCE.SLOTS.size()):
		var path: String="Panel/"+str(SOURCE.SLOTS[n])
		spec[path]={"visible":not slots[n].is_empty(),"activate":Callable(self,"_slot_tap").bind(target,n)}
		spec[path+"/Image"]={"role":"source_asset_slot","visible":false}
	return spec

## The class picture and the slot pictures of the row's present user; only the
## ones that differ are written.
func _row_pictures(scene: Node2D, cell: Dictionary) -> void:
	var ranking: RefCounted=_ranking()
	var id: String=cell.target.id
	var rank: int=ranking.rank(id,class_id>0)
	var ranked: int=ranking.class_of(id)
	if cell.pictures.get("class")!=ranked:
		cell.pictures["class"]=ranked
		_class_picture(scene,cell.out,"Panel/Nd_Normal/Img_Class",ranked,true)
		_class_picture(scene,cell.out,"Panel/Nd_MyInfo/Img_Class",ranked,false)
	var slots: Array=ranking.slots(id,class_id>0)
	for n: int in range(slots.size()):
		if slots[n].is_empty():continue
		var asset: int=slots[n].on if rank<=int(slots[n].max) else slots[n].off
		if cell.pictures.get(n)==asset:continue
		cell.pictures[n]=asset
		var located: Dictionary=_locate(scene,cell.out,"Panel/%s/Image" % SOURCE.SLOTS[n])
		if located.get("ok",false):Pictures.show(located.player,located.offset,Pictures.ui_image(_pack,asset))

## --- Changes --------------------------------------------------------------------

## What the mounted window shows; the ranking changes once a day.
func _mark() -> Array:
	var who: Dictionary=_who(RANKING.PLAYER)
	return [_ranking().version,who.name,who.clan]

func _tick() -> void:
	if not is_open() or _state()==null or not _dragging.is_empty():return
	if _mark()!=_shown:
		if not _refresh_shown():_stage()
		return
	var text: String=_left_text()
	if text==_bound[A+"Label_Notice_1"].text:return
	var located: Dictionary=_locate(_scene,_out,A+"Label_Notice_1")
	if located.get("ok",false) and located.player.set_bound_text(located.offset,text).get("ok",false):_bound[A+"Label_Notice_1"]["text"]=text

## Writes the present board into the mounted window. False when a part could
## not be written.
func _refresh_shown(top: bool=false) -> bool:
	close_probability()
	var before: Dictionary=_bound
	if not _apply_changed_bindings(_scene,_out,before,_spec()):return false
	var filled: Dictionary=_fill_rows(_scene,_out,_ranking().board(class_id),top)
	last_result["filled"]=filled
	return filled.get("ok",false)

func _choose_class(id: int) -> Dictionary:
	if _dragged() or id==class_id:return {"ok":true}
	var last: int=class_id
	class_id=id
	for changed: int in [last,id]:
		var cell: Dictionary=_classes[changed]
		var spec: Dictionary=_class_spec(changed)
		_apply_changed_bindings(cell.scene,cell.out,cell.spec,spec)
		cell.spec=spec
	return {"ok":true} if _refresh_shown(true) else _stage()

## --- Slot help ------------------------------------------------------------------

func _slot_tap(target: Dictionary, n: int) -> Dictionary:
	if _dragged():return {"ok":true,"ignored_after_drag":true}
	var view: Dictionary=_ranking().slots(target.id,class_id>0)[n]
	if view.is_empty():return {"ok":true}
	close_probability()
	var out: Dictionary={}
	var spec: Dictionary={"Nd_Help/Text_Title":{"role":"source_text","text":view.name},
		"Nd_Help/Text_Line_1":{"role":"source_text","text":"\n".join(RANKING.shown_lines([view]))}}
	var built: Dictionary=_scene_of(HELP,spec,out)
	if not built.get("ok",false):return built
	_guard(built.scene)
	var design: Vector2=_node_design_centre()
	built.scene.position=Vector2(design.x+HELP_AT.x,design.y-HELP_AT.y)
	built.scene.z_index=5
	_scene.add_child(built.scene)
	_help={"scene":built.scene,"out":out,"spec":spec}
	return {"ok":true,"help":view.id}

## Ranking_All stands at the middle of the design frame.
func _node_design_centre() -> Vector2:
	var at: Array=_node_options(_out,"Ranking_All_Layout").get("widgetOptions",_node_options(_out,"Ranking_All_Layout").get("nodeOptions",{})).get("position",[600,337.5])
	return Vector2(float(at[0]),-float(at[1]))

## The help takes every touch and closes when the finger lifts; nothing behind
## it is reached (the controller also hands the buttons to probability_scene).
func _guard(scene: Node2D) -> void:
	var guard:=Control.new()
	guard.name="RankingHelpTouch"
	guard.position=Vector2(-4000.0,-4000.0)
	guard.size=Vector2(8000.0,8000.0)
	guard.mouse_filter=Control.MOUSE_FILTER_STOP
	guard.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventScreenTouch and not event.pressed:close_probability.call_deferred())
	scene.add_child(guard)

func probability_scene() -> Node2D:
	return _help.scene if is_open() and not _help.is_empty() and is_instance_valid(_help.scene) else null

## The back key closes the help first.
func close_probability() -> bool:
	if probability_scene()==null:return false
	_help.scene.hide()
	_help.scene.queue_free()
	_help={}
	return true
