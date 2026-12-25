extends RefCounted
const FeatureReview=preload("res://scripts/ui/original_ui/source_main_awakening_review.gd")
## Map_All's 월드맵 and 던전 tabs: the original Map_Tab_World / Map_Tab_Dungeon
## over the open map (in place of the area tab), with the original world
## picture (MapImg/WorldMap.png) and the original UIMapShortcut rows as its
## markers (Village_* / Field_* / Dungeon_*: ImageX / ImageY on that picture,
## AreaID -> UIMapArea). The markers use the filters' own Com_Icn_Map_*On
## icons.
## - 월드맵: 필드 / 던전 / 마을 (Nd_CheckBox) toggle their markers.
## - 던전: the Dungeon_* entrances; 출구 toggles them. 지형맵 is the only map
##   art in the pack (평면맵 says so); the dungeon NPC filters belong to a
##   floor's own map (the area tab inside a dungeon) and stay out here.
## - 공성전: Map_Tab_Siege with the castle's own picture (UIMapSiege ->
##   UIMapImageInfo), who holds it and the time left, and in a siege on this
##   map 아군 / 적군 / 일반 as the original dots (일반: the guards). The list of
##   castles is left out: 켄트 성 is the only one with a siege.
## A drag pans the picture; a tap on a marker offers the area's teleport
## (current523_map_teleport quote, HUD confirmation, the world's own move),
## or says the area has no teleport.
const NamedTree=preload("res://scripts/ui/original_ui/source_main_named_tree.gd")
const SourceMaterial=preload("res://scripts/ui/original_ui/source_material.gd")
const DEF=preload("res://scripts/resources/current523_definition_rows.gd")
const AREAS=preload("res://scripts/maps/current523_map_areas.gd")
const MAP_TELEPORT=preload("res://scripts/maps/current523_map_teleport.gd")
const WORLD_MEMBER="UI/Map/Map_Tab_World.csb"
const DUNGEON_MEMBER="UI/Map/Map_Tab_Dungeon.csb"
const SIEGE_MEMBER="UI/Map/Map_Tab_Siege.csb"
const IMAGES=preload("res://scripts/ui/source523_image_assets.gd")
const RULES=preload("res://scripts/siege523/castle_rules.gd")
## Btn_Dot_<n> of Map_Tab_Siege and Com_Siege_Dot_<n>.png of Map_Dot_Siege.
const DOTS: Dictionary={"ally":1,"foe":3,"other":4}
const KINDS: Dictionary={"Field":"field","Dungeon":"dungeon","Village":"village"}
const MARKER_SCALE: float=0.6
const TAP_RADIUS: float=34.0
const TAP_SLOP: float=12.0
static var shown_kinds: Dictionary={"field":true,"dungeon":true,"village":true}
static var shown_dots: Dictionary={"ally":true,"foe":true,"other":true}
var _dot_nodes: Array[Sprite2D]=[]
var _siege_words: Array=[]
var _siege_castle: int=0
var mode: String=""
var _pack: RefCounted
var _hud: WeakRef
var _world: WeakRef
var _tree: RefCounted
var _scene: Node2D
var _out: Dictionary={}
var _scroll: Object
var _sprite: Sprite2D
var _layer: Node2D
var _textures: Dictionary={}
var _press: Vector2=Vector2.INF
var _moved: float=0.0
## The markers drawn: [{kind, area_id, name, node}] (tests and diagnostics).
var markers: Array=[]
var last_result: Dictionary={}

static func available(pack: RefCounted) -> bool:
	var scenes: Dictionary=pack.manifest.get("scenes",{}) if pack!=null else {}
	return scenes.has(WORLD_MEMBER) and scenes.has(DUNGEON_MEMBER)

func configure(pack: RefCounted, hud: Node, world: Node) -> void:
	_pack=pack
	_hud=weakref(hud)
	_world=weakref(world)
	_tree=NamedTree.new(pack)

func is_open() -> bool:
	return is_instance_valid(_scene)

func scene() -> Node2D:
	return _scene if is_instance_valid(_scene) else null

## Mounts the tab (`which`: "World", "Dungeon" or "Siege") right after `area_node` (the
## Map_All area project), which it hides; the tab bar stays above.
## `here` is the UIMapArea the player stands in (0: unknown).
func open(which: String, area_node: Node2D, here: int=0) -> Dictionary:
	if which=="Siege" and siege_picture().is_empty():return _remember({"ok":false,"code":"source_map_overview_siege_unavailable"})
	close()
	mode=which
	# The picture is of one castle: the view stays with it.
	if which=="Siege":_siege_castle=_war().castle
	var member: String={"World":WORLD_MEMBER,"Siege":SIEGE_MEMBER}.get(which,DUNGEON_MEMBER)
	var spec: Dictionary={}
	for fx: String in ["Fx_CloudLoop_01","Fx_CloudLoop_02","Fx_Smog"]:spec["Panel_Map/"+fx]={"exclude":true}
	spec["Panel_Map/ScrollView"]={"role":"source_scroll","control_local":true,"input":Callable(self,"_scroll_input")}
	if which=="World":
		for name: String in KINDS:
			var on: bool=bool(shown_kinds[KINDS[name]])
			spec["Nd_CheckBox/Btn_%s_On" % name]={"visible":on,"activate":Callable(self,"toggle").bind(KINDS[name])}
			spec["Nd_CheckBox/Btn_%s_Off" % name]={"visible":not on,"activate":Callable(self,"toggle").bind(KINDS[name])}
	elif which=="Siege":
		for kind: String in DOTS:
			var on: bool=bool(shown_dots[kind])
			spec["CheckBox_Area/Btn_Dot_%d_On" % DOTS[kind]]={"visible":on,"activate":Callable(self,"toggle_dots").bind(kind)}
			spec["CheckBox_Area/Btn_Dot_%d_Off" % DOTS[kind]]={"visible":not on,"activate":Callable(self,"toggle_dots").bind(kind)}
		spec["Panel_Map/ListView_Button"]={"exclude":true}
		_siege_words=siege_texts()
		spec["Nd_Title/Label"]={"role":"source_text","text":_siege_words[0]}
		spec["Nd_Title/Label_Time"]={"role":"source_text","text":_siege_words[1]}
	else:
		var on: bool=bool(shown_kinds.dungeon)
		spec["Btn_Entrance_On"]={"visible":on,"activate":Callable(self,"toggle").bind("dungeon")}
		spec["Btn_Entrance_Off"]={"visible":not on,"activate":Callable(self,"toggle").bind("dungeon")}
		spec["Btn_Normal_On"]={"visible":true,"activate":func() -> Dictionary: return {"ok":true,"same":true}}
		spec["Btn_Normal_Off"]={"visible":false}
		spec["Btn_WnB_On"]={"visible":false}
		spec["Btn_WnB_Off"]={"visible":true,"activate":Callable(self,"_flat_map")}
		spec["Nd_CheckBox_2"]={"exclude":true}
		spec["Nd_Zoom"]={"exclude":true}
		spec["Nd_Title/Label"]={"role":"source_text","text":"던전 입구"}
	_out={}
	var built: Dictionary=_tree.scene_of(member,spec,_out)
	if not built.get("ok",false):return _remember(built)
	_scene=built.scene
	var parent: Node=area_node.get_parent()
	parent.add_child(_scene)
	parent.move_child(_scene,area_node.get_index()+1)
	area_node.visible=false
	var located: Dictionary=NamedTree.locate(_scene,_out,"Panel_Map/ScrollView")
	var scroll_node: Variant=located.player.source_nodes.get(located.offset) if located.get("ok",false) else null
	_scroll=scroll_node.get_meta("source_scroll") if is_instance_valid(scroll_node) and scroll_node.has_meta("source_scroll") else null
	var map: Dictionary=NamedTree.locate(_scene,_out,"ScrollView/Sp_Map" if which=="Siege" else "ScrollView/Sp_WorldMap")
	var owner: Variant=map.player.source_nodes.get(map.offset) if map.get("ok",false) else null
	var sprite: Variant=owner.get_meta("source_sprite") if is_instance_valid(owner) and owner.has_meta("source_sprite") else null
	_sprite=sprite if sprite is Sprite2D else null
	if _scroll==null or _sprite==null or _sprite.texture==null:
		close(area_node)
		return _remember({"ok":false,"code":"source_map_overview_picture_missing"})
	if which=="Siege":
		_sprite.texture=siege_picture().texture
		_sprite.region_enabled=false
	_clip()
	_center(0 if which=="Siege" else here) # The siege picture has its own pixels.
	if which=="Siege":
		_layer=Node2D.new()
		_layer.name="MapSiegeDots"
		_sprite.add_child(_layer)
		var second:=Timer.new()
		second.autostart=true
		second.timeout.connect(refresh_siege)
		_scene.add_child(second)
		refresh_siege()
		return _remember({"ok":true,"mode":mode,"dots":_dot_nodes.size()})
	_draw_markers()
	return _remember({"ok":true,"mode":mode,"markers":markers.size()})

func close(area_node: Node2D=null) -> void:
	if is_instance_valid(_scene):
		_scene.get_parent().remove_child(_scene)
		_scene.queue_free()
	_scene=null
	_scroll=null
	_sprite=null
	_layer=null
	markers=[]
	_dot_nodes.clear()
	_siege_castle=0
	_press=Vector2.INF
	if is_instance_valid(area_node):area_node.visible=true

func _remember(result: Dictionary) -> Dictionary:
	last_result=result
	return result

## The UIMapShortcut rows of this tab: [{kind, area_id, pixel}].
func shortcuts() -> Array:
	var out: Array=[]
	if DEF.not_installed() or DEF.row_count("UIMapShortcut")<=0:return out
	for row: Dictionary in DEF.rows("UIMapShortcut"):
		var kind: String=str(KINDS.get(str(row.get("Name","")).get_slice("_",0),""))
		if kind.is_empty() or (mode=="Dungeon" and kind!="dungeon"):continue
		out.append({"kind":kind,"area_id":int(row.get("AreaID",0)),"pixel":Vector2(float(row.get("ImageX",0)),float(row.get("ImageY",0)))})
	return out

static func area_of(area_id: int) -> Dictionary:
	var row: Dictionary=DEF.row("UIMapArea",area_id) if area_id>0 else {}
	return AREAS.area(int(row.get("WorldID",0)),area_id) if not row.is_empty() else {}

func _draw_markers() -> void:
	markers=[]
	if is_instance_valid(_layer):
		_layer.get_parent().remove_child(_layer)
		_layer.queue_free()
	_layer=Node2D.new()
	_layer.name="MapOverviewMarkers"
	var origin: Vector2=_sprite.get_rect().position
	for shortcut: Dictionary in shortcuts():
		if not bool(shown_kinds.get(shortcut.kind,false)):continue
		var area: Dictionary=area_of(int(shortcut.area_id))
		var texture: Texture2D=_texture(str(shortcut.kind))
		if texture==null:continue
		var icon:=Sprite2D.new()
		icon.texture=texture
		icon.material=SourceMaterial.original_default(texture)
		icon.scale=Vector2.ONE*MARKER_SCALE
		icon.position=origin+Vector2(shortcut.pixel)
		_layer.add_child(icon)
		markers.append({"kind":shortcut.kind,"area_id":int(shortcut.area_id),"name":str(area.get("name","")),"node":icon})
	_sprite.add_child(_layer)

func _texture(kind: String) -> Texture2D:
	var name: String={"field":"Field","dungeon":"Dungeon","village":"Village"}[kind]
	if not _textures.has(kind):
		_textures[kind]=_pack.texture({"path":"Com_Icn_Map_%sOn.png" % name,"plistFile":"UI_Resource/Atlas_Common.plist","resourceType":1},true)
	return _textures[kind]

func toggle(kind: String) -> Dictionary:
	shown_kinds[kind]=not bool(shown_kinds.get(kind,false))
	var on: bool=bool(shown_kinds[kind])
	var names: Array=[]
	if mode=="World":
		var button: String={"field":"Field","dungeon":"Dungeon","village":"Village"}[kind]
		names=[["Nd_CheckBox/Btn_%s_On" % button,on],["Nd_CheckBox/Btn_%s_Off" % button,not on]]
	else:names=[["Btn_Entrance_On",on],["Btn_Entrance_Off",not on]]
	for entry: Array in names:
		var located: Dictionary=NamedTree.locate(_scene,_out,str(entry[0]))
		if located.get("ok",false):located.player.set_bound_visible(located.offset,bool(entry[1]))
	_draw_markers()
	return {"ok":true,"kind":kind,"shown":on,"markers":markers.size()}

func _flat_map() -> Dictionary:
	return _say("평면맵 자료가 없어 지형맵으로 표시합니다.")

func _say(text: String) -> Dictionary:
	var hud: Object=_hud.get_ref() if _hud!=null else null
	if hud!=null and hud.has_method("show_message"):hud.call("show_message",text)
	return {"ok":true,"message":text}

## --- 공성전 --------------------------------------------------------------------

func _war() -> Object:
	var world: Node=_world.get_ref() if _world!=null else null
	var users: Variant=world.get("ai_users") if world!=null else null
	var war: Variant=(users.castle_war(_siege_castle) if _siege_castle>0 else users.siege_war()) if users is Object else null
	return war if war is Object and war.status().get("ok",false) else null

## {info, texture} of the castle's picture; {} = this pack or siege has none.
func siege_picture() -> Dictionary:
	var war: Object=_war()
	if war==null or not _pack.manifest.get("scenes",{}).has(SIEGE_MEMBER):return {}
	for row: Dictionary in DEF.related("UIMapSiege","CastleID",war.castle):
		var info: Dictionary=DEF.row("UIMapImageInfo",int(row.get("UIMapImageInfoID",0)))
		var found: Dictionary=IMAGES.resolve_asset(int(info.get("ImageID",0))) if not info.is_empty() else {}
		if found.get("texture") is Texture2D and float(info.get("Ratio",0))>0.0:return {"info":info,"texture":found.texture}
	return {}

func siege_texts() -> Array:
	var now: Dictionary=_war().status()
	if not now.running:
		return ["%s · %s" % [now.name,RULES.text("UITextData_Korean",19203,"소유 혈맹 : {0}",[now.owner])],
			"%s %s" % [RULES.text("UITextData_Korean",19253,"{0} 쟁탈까지 남은시간 :",[now.name]),RULES.clock(now.next)]]
	if now.crown:return [RULES.text("UITextData_Korean",19243,"{0}의 면류관을 빼앗아야 합니다!",[now.name]),RULES.clock(now.left)]
	return ["%s(%s)" % [RULES.text("UITextData_Korean",19183,"수성혈"),now.holder],RULES.text("UITextData_Korean",19193,"남은 수비 시간 :")+" "+RULES.clock(now.hold)]

## Where a place of the open map lies on the picture. The way of reading
## UIMapImageInfo is the project's own (current523_world_map_coordinates.gd).
func siege_pixel(at: Vector2, info: Dictionary) -> Vector2:
	var world: Node=_world.get_ref()
	var base: Vector2=world.field_map.coordinates.components_to_world([float(info.BaseLocX)+0.5,float(info.BaseLocY)+0.5])
	return Vector2(float(info.BasePixelX),float(info.BasePixelY))+(at-base)/float(info.Ratio)

func refresh_siege() -> void:
	var war: Object=_war()
	if mode!="Siege" or not is_open() or war==null:return
	var words: Array=siege_texts()
	for index: int in 2:
		if words[index]==_siege_words[index]:continue
		var located: Dictionary=NamedTree.locate(_scene,_out,["Nd_Title/Label","Nd_Title/Label_Time"][index])
		if located.get("ok",false):located.player.set_bound_text(located.offset,words[index])
	_siege_words=words
	var picture: Dictionary=siege_picture()
	var used: int=0
	if not picture.is_empty() and is_instance_valid(_layer):
		var origin: Vector2=_sprite.get_rect().position
		var area:=Rect2(Vector2.ZERO,picture.texture.get_size())
		for dot: Dictionary in war.map_dots():
			if not bool(shown_dots[dot.side]):continue
			var pixel: Vector2=siege_pixel(dot.at,picture.info)
			if not area.has_point(pixel):continue
			if used==_dot_nodes.size():
				_dot_nodes.append(Sprite2D.new())
				_layer.add_child(_dot_nodes[used])
			var icon: Sprite2D=_dot_nodes[used]
			icon.texture=_dot_texture(dot.side)
			icon.scale=Vector2.ONE*(0.8 if dot.side=="other" else 1.0)
			icon.position=origin+pixel
			icon.set_meta("siege_side",dot.side)
			icon.show()
			used+=1
	for index: int in range(used,_dot_nodes.size()):_dot_nodes[index].hide()

func _dot_texture(kind: String) -> Texture2D:
	if not _textures.has(kind):
		_textures[kind]=_pack.texture({"path":"Com_Siege_Dot_%d.png" % DOTS[kind],"plistFile":"UI_Resource/Atlas_Common.plist","resourceType":1},true)
	return _textures[kind]

func toggle_dots(kind: String) -> Dictionary:
	shown_dots[kind]=not bool(shown_dots[kind])
	for entry: Array in [["On",shown_dots[kind]],["Off",not shown_dots[kind]]]:
		var located: Dictionary=NamedTree.locate(_scene,_out,"CheckBox_Area/Btn_Dot_%d_%s" % [DOTS[kind],entry[0]])
		if located.get("ok",false):located.player.set_bound_visible(located.offset,bool(entry[1]))
	refresh_siege()
	return {"ok":true,"kind":kind,"shown":shown_dots[kind]}

## --- Pan and tap -------------------------------------------------------------

func scroll_control() -> Control:
	return _scroll.input_control() if _scroll!=null and is_instance_valid(_scroll) else null

func _bounds() -> Rect2:
	var extent: Vector2=_scroll._extent
	var inner: Vector2=_scroll.original_inner_size
	var size: Vector2=_sprite.get_rect().size*_sprite.global_scale/maxf(0.0001,_scroll.global_scale.x)
	inner=Vector2(maxf(inner.x,size.x),maxf(inner.y,size.y))
	return Rect2(Vector2(extent.x-inner.x,0.0),Vector2(inner.x-extent.x,inner.y-extent.y))

## The ScrollView shows its content inside its own extent (Cocos clipping):
## a rectangle mask over the scroll content.
func _clip() -> void:
	var content: Node2D=_scroll.content
	var extent: Vector2=_scroll._extent
	var mask:=Polygon2D.new()
	mask.name="MapOverviewClip"
	mask.polygon=PackedVector2Array([Vector2(0,-extent.y),Vector2(extent.x,-extent.y),Vector2(extent.x,0),Vector2(0,0)])
	mask.clip_children=CanvasItem.CLIP_CHILDREN_ONLY
	var index: int=content.get_index()
	_scroll.remove_child(content)
	mask.add_child(content)
	_scroll.add_child(mask)
	_scroll.move_child(mask,index)

## The player's area in the middle of the view; on 던전 the entrance nearest to
## it. Without a marker of its own the picture's middle.
func _center(here: int) -> void:
	var bounds: Rect2=_bounds()
	_scroll.content.position=bounds.get_center()
	var at: Vector2=_marker_pixel(here)
	if not at.is_finite():return
	if mode=="Dungeon":
		var entrances: Array=shortcuts()
		entrances.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return at.distance_squared_to(a.pixel)<at.distance_squared_to(b.pixel))
		if not entrances.is_empty():at=entrances[0].pixel
	var control: Control=scroll_control()
	var shown: Vector2=control.get_global_transform_with_canvas().affine_inverse()*(_sprite.get_global_transform_with_canvas()*(_sprite.get_rect().position+at))
	var next: Vector2=_scroll.content.position+control.size*0.5-shown
	_scroll.content.position=Vector2(clampf(next.x,bounds.position.x,bounds.end.x),clampf(next.y,bounds.position.y,bounds.end.y))

## The world-picture pixel of an area: its own UIMapShortcut, else that of the
## nearest area with one on the same Land.
static var _pixels: Dictionary={}
static func _marker_pixel(area_id: int) -> Vector2:
	if _pixels.get("generation")!=DEF.cache_generation():_pixels={"generation":DEF.cache_generation()}
	if not _pixels.has(area_id):_pixels[area_id]=_find_marker_pixel(area_id)
	return _pixels[area_id]

static func _find_marker_pixel(area_id: int) -> Vector2:
	var here: Dictionary=area_of(area_id)
	var best: Vector2=Vector2.INF
	var least: float=INF
	if here.is_empty():return best
	for row: Dictionary in DEF.rows("UIMapShortcut"):
		var area: Dictionary=area_of(int(row.get("AreaID",0)))
		if area.is_empty() or int(area.land_id)!=int(here.land_id):continue
		var distance: float=0.0 if int(area.area_id)==area_id else (area.box as Rect2).get_center().distance_to((here.box as Rect2).get_center())
		if distance<least:
			least=distance
			best=Vector2(float(row.get("ImageX",0)),float(row.get("ImageY",0)))
	return best

## The scroll's input (control-local events): drag pans, a short tap picks.
func _scroll_input(event: InputEvent) -> void:
	if _scroll==null:return
	if event is InputEventScreenTouch or event is InputEventMouseButton:
		if event.pressed:
			_press=event.position
			_moved=0.0
		elif _press.is_finite():
			var tapped: bool=_moved<=TAP_SLOP and not (event is InputEventScreenTouch and event.canceled)
			_press=Vector2.INF
			if tapped:tap_at(scroll_control().get_global_transform_with_canvas()*event.position)
	elif (event is InputEventScreenDrag or event is InputEventMouseMotion) and _press.is_finite():
		_moved+=event.relative.length()
		var bounds: Rect2=_bounds()
		var next: Vector2=_scroll.content.position+event.relative
		_scroll.content.position=Vector2(clampf(next.x,bounds.position.x,bounds.end.x),clampf(next.y,bounds.position.y,bounds.end.y))

## A tap at a viewport point: the nearest marker within reach offers its move.
func tap_at(viewport_point: Vector2) -> Dictionary:
	var best: Dictionary={}
	var best_distance: float=TAP_RADIUS
	for marker: Dictionary in markers:
		var node: Node2D=marker.node
		var distance: float=(node.get_global_transform_with_canvas().origin).distance_to(viewport_point)
		if distance<=best_distance:
			best=marker
			best_distance=distance
	if best.is_empty():return {"ok":false,"code":"source_map_overview_no_marker"}
	return offer(int(best.area_id))

## The marker's area: its teleport behind the HUD confirmation, or a notice.
func offer(area_id: int) -> Dictionary:
	var area: Dictionary=area_of(area_id)
	var world: Node=_world.get_ref() if _world!=null else null
	var hud: Object=_hud.get_ref() if _hud!=null else null
	if area.is_empty() or world==null or hud==null:return _remember(_say("지역 정보를 찾을 수 없습니다."))
	if str(area.destination_id).is_empty():return _remember(_say("%s · 순간이동할 수 없는 지역입니다." % str(area.name)))
	var quote: Dictionary=MAP_TELEPORT.quote(world,str(area.destination_id))
	if not quote.get("ok",false):return _remember(_say("%s · %s" % [str(area.name),str(quote.get("reason",""))]))
	if not hud.has_method("confirm_action"):return _remember({"ok":false,"code":"source_map_overview_confirmation_missing"})
	var destination: String=str(area.destination_id)
	var text: String="%s%s 순간이동합니다.\n텔레포트 비용: %s" % [str(area.name),_direction(str(area.name)),_number(int(area.price))]
	FeatureReview.request(hud,"순간 이동",text,"이동",func(_count: int) -> void:_teleport(destination))
	return _remember({"ok":true,"offered":destination,"area":str(area.name),"price":int(area.price)})

func _teleport(destination: String) -> void:
	var world: Node=_world.get_ref() if _world!=null else null
	var hud: Object=_hud.get_ref() if _hud!=null else null
	if world==null:return
	var result: Dictionary
	if world.has_method("current523_map_teleport_loading"):result=await world.call("current523_map_teleport_loading",destination)
	else:result=world.call("current523_map_teleport",destination)
	if hud!=null and hud.has_method("show_message"):hud.call("show_message",str(result.get("reason","")))
	if result.get("ok",false) and hud!=null and hud.has_method("toggle_map"):
		var controller: Variant=hud.get("original_main_ui_controller")
		if is_instance_valid(controller) and controller.has_method("world_map_is_open") and controller.world_map_is_open():hud.call("toggle_map")

## 으로 / 로 after a name (로 after a vowel or ㄹ).
static func _direction(word: String) -> String:
	var code: int=word.unicode_at(word.length()-1) if not word.is_empty() else 0
	if code<0xAC00 or code>0xD7A3:return "로" if code in [49,55,56] else "(으)로"
	return "로" if (code-0xAC00)%28 in [0,8] else "으로"

static func _number(value: int) -> String:
	var text: String=str(absi(value))
	var out: String=""
	while text.length()>3:
		out=","+text.right(3)+out
		text=text.left(text.length()-3)
	return text+out
