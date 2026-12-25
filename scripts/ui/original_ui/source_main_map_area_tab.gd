extends RefCounted
## The original 523 지도 area tab (Map_Tab_Area) beyond the World picture:
## the map's area list (ListView_Button with Map_List_Button rows: name,
## level, lock), the 필드 / 던전 / 마을 / 거점 filters (CheckBox_Land), the
## selected area's title (Nd_Title) and its 텔레포트 비용 / 이동하기
## (Teleport_Enabled), plus Map_All's 지역 정보 button, which opens the original
## MapInfoScene (Map_Popup_AreaInfo: monster list, monster info, drop items).
## Rows, names, levels, costs and the move are the original UIMapArea /
## LandTeleport rows (current523_map_areas, current523_map_teleport); the
## move is world.current523_map_teleport (cost debited and saved there).
## A tap on the map picture keeps walking there (current523_world_map_input)
## and also selects the area at that cell with its coordinates in the title
## (TWILIGHT 근사: nearest area box of the same Land).
## Zoom (Nd_Page): Btn_Plus / Btn_Minus step the picture through the three
## page marks (Sp_PageOn_0..2) around the view's middle (ZOOM_SCALES: TWILIGHT
## 근사, the client's zoom table is not in the 523 data); taps and drags keep
## working on the scaled picture. Map_All 내 위치 보기 (Btn_SelfPosition)
## scrolls back to the player and selects the player's area.
## The bookmark filter shows saved UIMapArea IDs from this World. Its stars
## select favorites independently of the existing area and movement actions.
## NPC filters (CheckBox_Area: 상인 / 창고 / 신녀 / 기타): each toggles the
## markers of the field's placed town NPCs (field.data.npc_spawn, by their
## original dialog actions: shop/buyback, warehouse, restore or a 신녀 title,
## the rest) on the map picture, drawn with the filter's own
## Com_Icn_Map_*On icon at the NPC's image pixel (current523_map_images
## image_pixel). The authored defaults (상인, 창고 On) start the session.
## CheckBox_Area is authored on CheckBox_Land's place: the zoomed-in map
## (Nd_Page above the first mark) shows the NPC filters and markers, the
## whole picture the 필드 / 던전 / 마을 / 거점 filters.
## Map_All quick teleport slots are outside this tab.
## An older UI pack (ui42 and before: Map_Tab_Area scoped to the picture and
## the world row) has none of these nodes: available() is false and the map
## stays as it was.
const NamedTree=preload("res://scripts/ui/original_ui/source_main_named_tree.gd")
const Icons=preload("res://scripts/ui/original_ui/source_native_icon_scenes.gd")
const Images=preload("res://scripts/ui/source523_image_assets.gd")
const SLOT_EXCLUDED=preload("res://scripts/ui/original_ui/source_main_currency_window.gd").SLOT_EXCLUDED
const AREAS=preload("res://scripts/maps/current523_map_areas.gd")
const MAP_TELEPORT=preload("res://scripts/maps/current523_map_teleport.gd")
const Router=preload("res://scripts/ui/original_ui/source_button_router.gd")
const SourceButton=preload("res://scripts/ui/original_ui/source_button.gd")
const SourceMaterial=preload("res://scripts/ui/original_ui/source_material.gd")
const AREA="UI/Map/Map_Tab_Area.csb"
const ROW="UI/Map/Map_List_Button.csb"
const INFO="UI/MapInfoScene.csb"
const POPUP="UI/Map/Map_Popup_AreaInfo.csb"
const MONSTER_ROW="UI/Map/Map_Popup_AreaInfo_List_Button.csb"
const INFO_ROW="UI/Map/Map_Popup_AreaInfo_List_MonterInfo.csb"
const DROP_ROW="UI/Map/Map_Popup_AreaInfo_List_DropItem.csb"
## Nd_Gradation, ListView_Button, CheckBox_Land, Teleport_Enabled, Nd_Title.
const ROOTS: Array[int]=[37984,37560,11324,9140,3672]
## Map_All Btn_AreaInfo (지역 정보).
const AREA_INFO_BUTTON=2032
## Nd_Page (zoom) and Map_All Btn_SelfPosition with its icon and label.
const ZOOM_ROOT=4588
const SELF_POSITION: Array[int]=[5852,6292,5904]
const SELF_ICON: Dictionary={"path":"Com_Icn_Memory_MapOn.png","plistFile":"UI_Resource/Atlas_Common.plist","resourceType":1}
const ZOOM_SCALES: Array[float]=[1.0,1.5,2.0]
## The ScrollView holding the map picture.
const MAP_SCROLL=44388
const FILTER_NAMES: Dictionary={"field":"Field","dungeon":"Dungeon","village":"Village","base":"Base"}
## Label_Message "즐겨찾기 등록된 지역이 없습니다."
const FAVORITES_EMPTY: int=36848
const FAVORITES_KEY="world_map_area_favorites"
const FAVORITES_ROOTS: Array[int]=[584,36212]
const FAVORITES_NODES: Array[int]=[584,640,692,1032,2076,2128,2472,36212,36264]
const STAR_REF: Dictionary={"path":"Com_Icn_Star.png","plistFile":"UI_Resource/Atlas_Common.plist","resourceType":1}
const STAR_NAME: StringName=&"MapAreaFavorite"
const MAP_IMAGES=preload("res://scripts/maps/current523_map_images.gd")
## CheckBox_Area: the NPC filters (key -> button name), authored On/Off.
const NPC_ROOT=23684
const NPC_FILTERS: Dictionary={"shop":"Shop","warehouse":"Warehouse","priest":"Priest","etc":"Etc"}
static var npc_shown: Dictionary={"shop":true,"warehouse":true,"priest":false,"etc":false}
const NPC_MARKERS: StringName=&"MapNpcMarkers"
const NPC_MARKER_SCALE: float=0.5
var _npc_connected: bool=false
var _npc_textures: Dictionary={}
## The markers drawn last: [{kind, name, pixel}] (tests and diagnostics).
var npc_markers: Array=[]
var _pack: RefCounted
var _tree: RefCounted
var _hud: WeakRef
var _field: WeakRef
var _area_player: WeakRef
var _mount: WeakRef
var _out: Dictionary={}
var _world_id: int=0
var _land_id: int=-1
var _label: String=""
var _filter: String=""
var _selected: int=0
var _cell: Variant=null
var _rows: Array=[]
## The filtered areas of the list; only the rows near the view are mounted
## (an area list of a whole world built ~11,000 nodes at once).
var _areas: Array=[]
var _row_height: float=0.0
const ROW_MARGIN: int=3
var _content: Node2D
var _list_size: Vector2
var _scroll: float=0.0
## Rows kept ready above and below the visible ones: none in the frame that
## fills the list, one more each side per following frame (settle).
var _margin: int=ROW_MARGIN
var _scroll_min: float=0.0
var _drag: bool=false
var _moved: float=0.0
var _popup: Node2D
var _popup_monster: int=-1
var _popup_out: Dictionary={}
var _popup_monsters: Dictionary={}
var _popup_content: Dictionary={}
## [work, list] of the 지역 정보 rows and item pictures still to come.
var _popup_waiting: Array=[]
const SETTLE_USEC: int=4000
var _zoom: int=0
var _zoom_connected: bool=false
var _favorites_connected: bool=false
var _favorites_only: bool=false
var _star_texture: Texture2D
## The World of the field the map opened on (_world_id is the shown one).
var _home_world: int=0
var _marker: Sprite2D
var _marker_at: Vector2=Vector2.INF
var last_result: Dictionary={}

static func available(pack: RefCounted) -> bool:
	if pack==null:return false
	var scenes: Dictionary=pack.manifest.get("scenes",{})
	for member: String in [AREA,ROW,INFO,POPUP,MONSTER_ROW,INFO_ROW,DROP_ROW]:
		if not scenes.has(member):return false
	var scope: Variant=pack.manifest.get("node_scopes",{}).get(AREA)
	if not scope is Array:return false
	for offset: int in ROOTS+[10648,9196,3728]:
		if not (scope as Array).has(offset):return false
	return true

func configure(pack: RefCounted, hud: Node) -> Dictionary:
	if not available(pack):return {"ok":false,"code":"source_map_area_tab_pack_without_area_list"}
	_pack=pack
	_hud=weakref(hud)
	var scope: Variant=pack.manifest.get("node_scopes",{}).get(AREA)
	_zoom_connected=scope is Array and (scope as Array).has(ZOOM_ROOT)
	var roots: Array[int]=ROOTS.duplicate()
	if _zoom_connected:roots.append(ZOOM_ROOT)
	_favorites_connected=scope is Array and FAVORITES_NODES.all(func(offset: int) -> bool:return offset in scope)
	if _favorites_connected:roots.append_array(FAVORITES_ROOTS)
	if _favorites_connected and FAVORITES_EMPTY in scope:roots.append(FAVORITES_EMPTY)
	_npc_connected=_zoom_connected and scope is Array and (scope as Array).has(NPC_ROOT)
	if _npc_connected:roots.append(NPC_ROOT)
	_tree=NamedTree.new(pack,{AREA:roots})
	return {"ok":true,"zoom":_zoom_connected}

## Offsets and bindings the area project (Map_Tab_Area) adds for this tab.
func bind(field_map: Object, world_id: int, world_label: String) -> Dictionary:
	_world_id=world_id
	_home_world=world_id
	_label=world_label
	_field=weakref(field_map)
	_land_id=_land_of(field_map)
	_rows=[]
	_content=null
	_scroll=0.0
	_cell=null
	_zoom=0
	_favorites_only=false
	_star_texture=_pack.texture(STAR_REF,true) if _favorites_connected else null
	var here: Dictionary=_player_area()
	_selected=int(here.get("area_id",0))
	_filter=str(here.get("filter","")) if not here.is_empty() else "field"
	var spec: Dictionary={
		"ListView_Button":{"input":Callable(self,"_list_input")},
		"CheckBox_Land":{"visible":true},
		"Teleport_Enabled":{"visible":false},
		"Teleport_Enabled/Payment/Label":{"role":"source_text","text":"0"},
		"Teleport_Enabled/Btn_Teleport":{"activate":Callable(self,"_teleport_input")},
		"Nd_Title":{"visible":true},
		"Nd_Title/Label":{"role":"source_text","text":world_label},
	}
	for key: String in FILTER_NAMES:
		var name: String=FILTER_NAMES[key]
		spec["CheckBox_Land/Btn_%s_On" % name]={"visible":_filter==key,"activate":Callable(self,"_set_filter").bind(key)}
		spec["CheckBox_Land/Btn_%s_Off" % name]={"visible":_filter!=key,"activate":Callable(self,"_set_filter").bind(key)}
	if _star_texture!=null:
		spec["Btn_CheckBox/Btn_Collection"]={"visible":true,"activate":Callable(self,"_set_favorites_filter").bind(true)}
		# MAP_TAB_AREA (UIStaticTextData): the original button texts.
		spec["Btn_CheckBox/Btn_Collection/Label"]={"role":"source_text","text":"즐겨찾기 목록 보기"}
		spec["Btn_CheckBox/Btn_All"]={"visible":false,"activate":Callable(self,"_set_favorites_filter").bind(false)}
		spec["Btn_CheckBox/Btn_All/Label"]={"role":"source_text","text":"전체 목록 보기"}
		spec["Nd_Collection"]={"visible":false}
		spec["Nd_Collection/Label"]={"role":"source_text","text":"즐겨찾기 목록"}
	elif _favorites_connected:
		spec["Btn_CheckBox"]={"exclude":true}
		spec["Nd_Collection"]={"exclude":true}
	if _npc_connected:
		spec["CheckBox_Area"]={"visible":false}
		for key: String in NPC_FILTERS:
			var shown: bool=bool(npc_shown.get(key,false))
			spec["CheckBox_Area/Btn_%s_On" % NPC_FILTERS[key]]={"visible":shown,"activate":Callable(self,"toggle_npc_filter").bind(key)}
			spec["CheckBox_Area/Btn_%s_Off" % NPC_FILTERS[key]]={"visible":not shown,"activate":Callable(self,"toggle_npc_filter").bind(key)}
	if _zoom_connected:
		spec["Nd_Page"]={"visible":true}
		spec["Nd_Page/Btn_Plus"]={"activate":Callable(self,"zoom").bind(1)}
		spec["Nd_Page/Btn_Minus"]={"activate":Callable(self,"zoom").bind(-1)}
		for index: int in ZOOM_SCALES.size():
			spec["Nd_Page/Sp_PageOn_%d" % index]={"visible":index==_zoom}
			spec["Nd_Page/Sp_PageOff_%d" % index]={"visible":index!=_zoom}
	_out={}
	var bound: Dictionary=_tree.bind(AREA,"",[],spec,_out)
	return {"ok":true,"scope":bound.scope,"bindings":bound.bindings}

## Map_All binding of 지역 정보.
func area_info_binding() -> Dictionary:
	return {"role":"button","activate":Callable(self,"open_area_info")}

## Map_All 내 위치 보기 (offset -> binding; empty without its nodes in the pack).
func self_position_bindings() -> Dictionary:
	var scope: Variant=_pack.manifest.get("node_scopes",{}).get("UI/Map/Map_All.csb") if _pack!=null else null
	if not scope is Array:return {}
	for offset: int in SELF_POSITION:
		if not (scope as Array).has(offset):return {}
	return {5852:{"role":"button","activate":Callable(self,"self_position")},5904:{"role":"static_source_text"}}

## --- Zoom / 내 위치 ----------------------------------------------------------------

func zoom_level() -> int:
	return _zoom

## One Nd_Page step (+1 closer, -1 back) around the middle of the view.
func zoom(step: int) -> Dictionary:
	var player: Object=_area_player.get_ref() if _area_player!=null else null
	var node: Variant=player.get("source_nodes").get(MAP_SCROLL) if player!=null else null
	var scroll: Variant=node.get_meta("source_scroll") if is_instance_valid(node) and node.has_meta("source_scroll") else null
	var control: Control=scroll.input_control() if is_instance_valid(scroll) and scroll.has_method("input_control") else null
	if control==null or not is_instance_valid(scroll.content):return {"ok":false,"code":"source_map_area_tab_zoom_unavailable"}
	var next: int=clampi(_zoom+step,0,ZOOM_SCALES.size()-1)
	if next==_zoom:return {"ok":true,"unchanged":true,"zoom":_zoom}
	var content: Node2D=scroll.content
	var middle: Vector2=control.position+control.size*0.5
	var at: Vector2=content.transform.affine_inverse()*middle
	content.scale=Vector2.ONE*ZOOM_SCALES[next]
	content.position=middle-content.scale*at
	_zoom=next
	if _npc_connected:
		for root: String in ["CheckBox_Land","CheckBox_Area"]:
			var filters: int=_offset(root)
			if filters>=0:player.set_bound_visible(filters,(root=="CheckBox_Area")==(_zoom>0))
		refresh_npc_markers()
	for index: int in ZOOM_SCALES.size():
		for state: String in ["On","Off"]:
			var offset: int=_offset("Nd_Page/Sp_Page%s_%d" % [state,index])
			if offset>=0:player.set_bound_visible(offset,(state=="On")==(index==_zoom))
	return {"ok":true,"zoom":_zoom,"scale":ZOOM_SCALES[_zoom]}

## 내 위치 보기: back to the player's spot, the player's area selected.
func self_position() -> Dictionary:
	var hud: Node=_hud.get_ref() if _hud!=null else null
	var centred: Dictionary=hud.call("center_world_map_on_player") if hud!=null and hud.has_method("center_world_map_on_player") else {"ok":false}
	var here: Dictionary=_player_area()
	_cell=null
	if not here.is_empty():
		_selected=int(here.get("area_id",0))
		if str(here.get("filter",""))!=_filter and not str(here.get("filter","")).is_empty():
			_filter=str(here.filter)
			if not _favorites_only:_fill_rows()
	_show_selection()
	return {"ok":bool(centred.get("ok",false)),"selected":_selected,"centred":centred}

func presented(area_player: Node2D, mount: Node2D) -> Dictionary:
	_area_player=weakref(area_player)
	_mount=weakref(mount)
	var node: Variant=area_player.get("source_nodes").get(37560)
	var content: Variant=node.get_meta("source_list_content",null) if is_instance_valid(node) and node.has_meta("source_list_content") else null
	if not content is Node2D:return _remember({"ok":false,"code":"source_map_area_tab_list_content_missing"})
	_content=content
	_list_size=NamedTree.list_size(_out,_pack,AREA,"ListView_Button")
	var filled: Dictionary=_fill_rows()
	if not filled.get("ok",false):return _remember(filled)
	_show_selection()
	return _remember({"ok":true,"world_id":_world_id,"areas":AREAS.areas(_world_id).size(),"rows":_areas.size(),"mounted_rows":_rows.size(),"filter":_filter,"selected":_selected})

func close() -> void:
	close_area_info()
	_rows=[]
	_areas=[]
	_content=null
	_area_player=null
	_star_texture=null
	_npc_textures.clear()
	npc_markers=[]

func selected_area() -> Dictionary:
	return AREAS.area(_world_id,_selected)

func world_label() -> String:
	return _label

## Another continent's areas in this list (Map_All 말하는 섬 / 아덴 대륙).
func show_world(world_id: int, label: String) -> void:
	_world_id=world_id
	_label=label
	_cell=null
	_scroll=0.0
	_favorites_only=false
	var here: Dictionary=_player_area()
	_selected=int(here.get("area_id",0))
	_filter=str(here.get("filter","")) if not str(here.get("filter","")).is_empty() else "village"
	_fill_rows()
	_show_selection()
	refresh_npc_markers()
	refresh_self_marker()

## The player's spot on the open World's picture, with 내 위치 보기's own icon
## (the client's own mark is not in the pack). Moved only when the player does.
func refresh_self_marker() -> void:
	var player: Object=_area_player.get_ref() if _area_player!=null else null
	var owner: Variant=player.get("source_nodes").get(44440) if player!=null else null
	var sprite: Variant=owner.get_meta("source_sprite") if is_instance_valid(owner) and owner.has_meta("source_sprite") else null
	var world: Node=_world()
	var field: Object=_field.get_ref() if _field!=null else null
	if not sprite is Sprite2D or sprite.texture==null or _world_id!=_home_world or world==null or field==null:
		if is_instance_valid(_marker):_marker.hide()
		return
	var at: Vector2=world.player.global_position
	if is_instance_valid(_marker) and _marker.visible and at==_marker_at:return
	var pixel: Vector2=MAP_IMAGES.image_pixel(field.get("coordinates"),_world_id,at)
	if not is_instance_valid(_marker):
		_marker=Sprite2D.new()
		_marker.name="MapSelfPosition"
		_marker.texture=_pack.texture(SELF_ICON,true)
		_marker.material=SourceMaterial.original_default(_marker.texture)
		_marker.offset=Vector2(0,-14)
		_marker.z_index=1
		sprite.add_child(_marker)
	_marker_at=at
	_marker.visible=pixel.is_finite()
	if pixel.is_finite():_marker.position=sprite.get_rect().position+pixel

func filter() -> String:
	return _filter

func rows() -> Array:
	return _rows

## A tap on the map picture at source `cell`: its area is selected (filter
## follows) and the title names the area and the coordinates.
func select_cell(cell: Vector2) -> Dictionary:
	if _world_id!=_home_world or _land_id<0 or not cell.is_finite():return {"ok":false,"code":"source_map_area_tab_cell_invalid"}
	var found: Dictionary=AREAS.nearest(_world_id,_land_id,cell)
	_cell=Vector2i(floori(cell.x),floori(cell.y))
	if found.is_empty():
		_selected=0
		_show_selection()
		return {"ok":true,"area":{},"cell":_cell}
	_selected=int(found.area_id)
	if str(found.filter)!=_filter and not str(found.filter).is_empty():
		_filter=str(found.filter)
		if not _favorites_only:_fill_rows()
	_show_selection()
	return {"ok":true,"area":found,"cell":_cell,"approximation":AREAS.APPROXIMATION}

func _set_filter(key: String) -> Dictionary:
	if _filter==key and not _favorites_only:return {"ok":true,"unchanged":true}
	_filter=key
	_favorites_only=false
	_scroll=0.0
	var filled: Dictionary=_fill_rows()
	_show_selection()
	return filled

func _select(area_id: int) -> Dictionary:
	if _moved>12.0:return {"ok":true,"ignored_after_drag":true}
	_selected=area_id
	_cell=null
	_show_selection()
	return {"ok":true,"selected":area_id}

func _set_favorites_filter(enabled: bool) -> Dictionary:
	if _favorites_only==enabled:return {"ok":true,"unchanged":true}
	_favorites_only=enabled
	_scroll=0.0
	var filled: Dictionary=_fill_rows()
	_show_selection()
	return filled

func _favorites() -> Dictionary:
	var owner: Node=_world()
	var preferences: Variant=owner.get("ui_preferences") if owner!=null else null
	var stored: Variant=preferences.get(FAVORITES_KEY) if preferences is Dictionary else null
	return stored if stored is Dictionary else {}

func _favorite_key(area_id: int) -> String:
	return "%d:%d" % [_world_id,area_id]

func _toggle_favorite(area_id: int) -> Dictionary:
	var owner: Node=_world()
	if owner==null or not owner.has_method("_request_deferred_save") or AREAS.area(_world_id,area_id).is_empty():
		return {"ok":false,"code":"source_map_area_favorite_unavailable"}
	var favorites: Dictionary=_favorites().duplicate()
	var key: String=_favorite_key(area_id)
	var starred: bool=favorites.get(key)!=true
	if starred:favorites[key]=true
	else:favorites.erase(key)
	owner.ui_preferences[FAVORITES_KEY]=favorites
	owner._request_deferred_save()
	if _favorites_only:
		_fill_rows()
		_show_selection()
	else:
		for row: Dictionary in _rows:
			if row.area_id!=area_id:continue
			var icon: Sprite2D=row.scene.find_child("FavoriteStar",true,false) as Sprite2D
			if icon!=null:_show_star(icon,starred)
			break
	return {"ok":true,"area_id":area_id,"favorite":starred}

## --- Rows --------------------------------------------------------------------

func _fill_rows() -> Dictionary:
	if not is_instance_valid(_content):return {"ok":false,"code":"source_map_area_tab_list_content_missing"}
	for child: Node in _content.get_children():
		_content.remove_child(child)
		child.queue_free()
	_rows=[]
	_margin=0
	if _favorites_only:
		var favorites: Dictionary=_favorites()
		_areas=AREAS.areas(_world_id).filter(func(area: Dictionary) -> bool:return favorites.get(_favorite_key(int(area.area_id)))==true)
	else:
		_areas=AREAS.filtered(_world_id,_filter)
	_row_height=float(_tree.row_panel(ROW).size[1])
	if _row_height<=0.0:return {"ok":false,"code":"source_map_area_tab_row_size_missing"}
	_scroll_min=minf(0.0,_list_size.y-_row_height*float(_areas.size()))
	_scroll=clampf(_scroll,_scroll_min,0.0)
	_content.position.y=_scroll
	var mounted: Dictionary=_ensure_rows()
	if not mounted.get("ok",false):return mounted
	_set_filter_buttons()
	return {"ok":true,"rows":_areas.size(),"mounted_rows":_rows.size()}

## Called once per frame while the map is open: what the opening frame left
## out, a little at a time. Its places are already kept, so nothing moves.
func settle() -> void:
	if not _popup_waiting.is_empty():
		var started: int=Time.get_ticks_usec()
		while not _popup_waiting.is_empty() and Time.get_ticks_usec()-started<SETTLE_USEC:
			var waiting: Array=_popup_waiting.pop_front()
			if area_info_open():(waiting[0] as Callable).call()
	elif _margin<ROW_MARGIN and is_instance_valid(_content):
		_margin+=1
		_ensure_rows()

## The row indices on screen at the current scroll, with a small margin.
func visible_row_range() -> Vector2i:
	if _areas.is_empty() or _row_height<=0.0:return Vector2i(0,-1)
	var first: int=maxi(0,floori(-_scroll/_row_height)-_margin)
	var last: int=mini(_areas.size()-1,ceili((-_scroll+_list_size.y)/_row_height)+_margin)
	return Vector2i(first,last)

## Mounts the rows in visible_row_range() and frees the others. Each row is
## placed by its index (NamedTree.add_row), so the order of mounting is free.
func _ensure_rows() -> Dictionary:
	if not is_instance_valid(_content):return {"ok":false,"code":"source_map_area_tab_list_content_missing"}
	var window: Vector2i=visible_row_range()
	var kept: Array=[]
	var have: Dictionary={}
	for row: Dictionary in _rows:
		var index: int=int(row.index)
		if index<window.x or index>window.y:
			if is_instance_valid(row.scene):
				_content.remove_child(row.scene)
				row.scene.queue_free()
			continue
		kept.append(row)
		have[index]=true
	var level: int=_level()
	for index: int in range(window.x,window.y+1):
		if have.has(index):continue
		var area: Dictionary=_areas[index]
		var built: Dictionary=_row(area,level)
		if not built.get("ok",false):return built
		_tree.add_row(_content,ROW,built.scene,index,_list_size)
		kept.append({"area_id":int(area.area_id),"scene":built.scene,"out":built.out,"index":index})
	kept.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a.index)<int(b.index))
	_rows=kept
	return {"ok":true,"mounted_rows":_rows.size()}

func _row(area: Dictionary, level: int) -> Dictionary:
	var spec: Dictionary={"Panel":{"input":Callable(self,"_list_input")}}
	var chosen: bool=int(area.area_id)==_selected
	for state: String in ["Btn_Normal","Btn_Pressed"]:
		spec[state]={"visible":(state=="Btn_Pressed")==chosen,"activate":Callable(self,"_select").bind(int(area.area_id))}
		spec[state+"/Label"]={"role":"source_text","text":str(area.name)}
		var frame_name: String={3:"Img_Village",4:"Img_Dungeon",5:"Img_Field"}.get(int(area.type_id),"Img_Base")
		for frame: String in ["Img_Base","Img_Dungeon","Img_Field","Img_Village"]:spec[state+"/Nd_Bg/"+frame]={"visible":frame==frame_name}
	spec["Btn_CheckBox"]={"exclude":true}
	spec["Label_Lv"]={"role":"source_text","text":str(area.level_label)}
	spec["Nd_Lock"]={"visible":not str(area.destination_id).is_empty() and (level<int(area.min_level) or (int(area.get("max_level",0))>0 and level>int(area.max_level)))}
	var out: Dictionary={}
	var row_tree: RefCounted=NamedTree.new(_pack)
	var built: Dictionary=row_tree.scene_of(ROW,spec,out)
	if not built.get("ok",false):return built
	if _star_texture!=null:_add_favorite_button(built.scene,int(area.area_id))
	forward_drags(built.scene,Callable(self,"_list_input"))
	return {"ok":true,"scene":built.scene,"out":out}

func _add_favorite_button(scene: Node2D, area_id: int) -> void:
	# Map_List_Button's star project is trimmed from UI49. Its exact atlas
	# frame and the authored 45x31 hit rectangle remain usable independently.
	var panel: Node2D=scene.source_nodes.get(208)
	var origin: Node2D=panel.get_node_or_null("SourceContentOrigin") if is_instance_valid(panel) else null
	if origin==null:return
	var button:=SourceButton.new()
	button.name=STAR_NAME
	button.position=Vector2(150.5,-34.5)
	button.set_meta("source_button",button)
	button.bind_activation(Callable(self,"_toggle_favorite").bind(area_id),Vector2(45,31),true)
	var icon:=Sprite2D.new()
	icon.name="FavoriteStar"
	icon.position=Vector2(33,-21)
	icon.scale=Vector2(0.7,0.7)
	icon.texture=_star_texture
	icon.material=SourceMaterial.original_default(_star_texture)
	_show_star(icon,_favorites().get(_favorite_key(area_id))==true)
	button.add_child(icon)
	origin.add_child(button)

static func _show_star(icon: Sprite2D, starred: bool) -> void:
	SourceMaterial.bind_display(icon,Color8(255,166,0) if starred else Color8(255,255,255,127))

## A row's buttons hand their finger's drag to the list (router DRAG_META):
## a list whose rows are all buttons still scrolls on a phone.
static func forward_drags(node: Node, input: Callable) -> void:
	if node.has_meta("source_button"):
		var button: Variant=node.get_meta("source_button")
		if is_instance_valid(button) and not (button as Object).has_meta(Router.DRAG_META):(button as Object).set_meta(Router.DRAG_META,input)
	for child: Node in node.get_children():forward_drags(child,input)

func _set_filter_buttons() -> void:
	var player: Object=_area_player.get_ref() if _area_player!=null else null
	if player==null:return
	for key: String in FILTER_NAMES:
		for state: String in ["On","Off"]:
			var offset: int=_offset("CheckBox_Land/Btn_%s_%s" % [FILTER_NAMES[key],state])
			if offset>=0:player.set_bound_visible(offset,(state=="On")==(_filter==key and not _favorites_only))
	if _star_texture!=null:
		player.set_bound_visible(_offset("Btn_CheckBox/Btn_All"),_favorites_only)
		player.set_bound_visible(_offset("Btn_CheckBox/Btn_Collection"),not _favorites_only)
		player.set_bound_visible(_offset("Nd_Collection"),_favorites_only)
		player.set_bound_text(_offset("Nd_Collection/Label"),"즐겨찾기 목록 (%d)" % _areas.size())

func _show_selection() -> void:
	var filters: Object=_area_player.get_ref() if _area_player!=null else null
	var none: int=_offset("Label_Message")
	if filters!=null and none>=0:filters.set_bound_visible(none,_favorites_only and _areas.is_empty())
	for row: Dictionary in _rows:
		var chosen: bool=int(row.area_id)==_selected
		for state: String in ["Btn_Normal","Btn_Pressed"]:
			var located: Dictionary=NamedTree.locate(row.scene,row.out,state)
			if located.get("ok",false):located.player.set_bound_visible(located.offset,(state=="Btn_Pressed")==chosen)
	var player: Object=_area_player.get_ref() if _area_player!=null else null
	if player==null:return
	var area: Dictionary=AREAS.area(_world_id,_selected)
	var title: String=_label if area.is_empty() else str(area.name)
	if _cell is Vector2i:title+=" (%d, %d)" % [_cell.x,_cell.y]
	var label: int=_offset("Nd_Title/Label")
	if label>=0:player.set_bound_text(label,title)
	var teleport: bool=not area.is_empty() and not str(area.destination_id).is_empty()
	var panel: int=_offset("Teleport_Enabled")
	if panel>=0:player.set_bound_visible(panel,teleport)
	var price: int=_offset("Teleport_Enabled/Payment/Label")
	if price>=0 and teleport:player.set_bound_text(price,_number(int(area.price)))

func _offset(suffix: String) -> int:
	for key: String in _out:
		if key.ends_with("/"+suffix):return int(_out[key].offset)
	return -1

func _list_input(event: InputEvent) -> void:
	if not is_instance_valid(_content):return
	if event is InputEventScreenTouch or (event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT):
		_drag=event.pressed
		if event.pressed:_moved=0.0
		return
	var delta: float=0.0
	if event is InputEventScreenDrag:delta=event.relative.y
	elif event is InputEventMouseMotion and _drag:delta=event.relative.y
	elif event is InputEventMouseButton and event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
		delta=70.0*(1.0 if event.button_index==MOUSE_BUTTON_WHEEL_UP else -1.0)
	if delta==0.0:return
	var scale_y: float=absf(_content.get_global_transform_with_canvas().get_scale().y)
	if scale_y>0.0 and not event is InputEventMouseButton:delta/=scale_y
	_moved+=absf(delta)
	_scroll=clampf(_scroll+delta,_scroll_min,0.0)
	_content.position.y=_scroll
	_ensure_rows()

## --- Teleport ------------------------------------------------------------------

func _world() -> Node:
	var hud: Node=_hud.get_ref() if _hud!=null else null
	return hud.get_parent() if hud!=null else null

func _level() -> int:
	var world: Node=_world()
	return int(world.get("level")) if world!=null and world.get("level")!=null else 1

func _teleport_input() -> Dictionary:
	_teleport_requested_impl(true)
	return {"ok":true}


func _teleport_requested() -> Dictionary:
	return call("_teleport_requested_impl",false)


func _teleport_requested_impl(loading: bool) -> Dictionary:
	var world: Node=_world()
	var hud: Node=_hud.get_ref() if _hud!=null else null
	var area: Dictionary=AREAS.area(_world_id,_selected)
	if world==null or hud==null or area.is_empty() or str(area.destination_id).is_empty():return {"ok":false,"code":"source_map_area_tab_destination_required"}
	var quote: Dictionary=MAP_TELEPORT.quote(world,str(area.destination_id))
	if not quote.get("ok",false):
		if hud.has_method("show_message"):hud.call("show_message",str(quote.get("reason","")))
		if world.has_method("_offer_land_time"):world.call_deferred("_offer_land_time",str(quote.get("reason","")))
		return {"ok":false,"reason":str(quote.get("reason",""))}
	var result: Dictionary
	if loading and world.has_method("current523_map_teleport_loading"): result = await world.call("current523_map_teleport_loading",str(area.destination_id))
	else: result = world.call("current523_map_teleport",str(area.destination_id))
	if hud.has_method("show_message"):hud.call("show_message",str(result.get("reason","")))
	# Arrived: the map closes (the field it showed is left behind).
	if result.get("ok",false) and hud.has_method("toggle_map"):
		var controller: Variant=hud.get("original_main_ui_controller")
		if is_instance_valid(controller) and controller.has_method("world_map_is_open") and controller.world_map_is_open():hud.call("toggle_map")
	return {"ok":true,"requested":str(area.destination_id),"moved":bool(result.get("ok",false)),"result":result}

## --- 지역 정보 (MapInfoScene) --------------------------------------------------

func area_info_open() -> bool:
	return is_instance_valid(_popup) and not _popup.is_queued_for_deletion()

func open_area_info() -> Dictionary:
	var mount: Node2D=_mount.get_ref() if _mount!=null else null
	var area: Dictionary=AREAS.area(_world_id,_selected)
	if mount==null:return {"ok":false,"code":"source_map_area_info_mount_unavailable"}
	if area.is_empty():
		var hud: Node=_hud.get_ref() if _hud!=null else null
		if hud!=null and hud.has_method("show_message"):hud.call("show_message","지역을 먼저 선택하세요")
		return {"ok":false,"code":"source_map_area_info_area_required"}
	var field: Object=_field.get_ref() if _field!=null else null
	var monsters: Array=AREAS.monsters(_world_id,int(area.area_id),field)
	if _popup_monster<0 or not monsters.any(func(m: Dictionary) -> bool: return int(m.npc_id)==_popup_monster):
		_popup_monster=int(monsters[0].npc_id) if not monsters.is_empty() else -1
	return _stage_popup(mount,area,monsters)

func close_area_info() -> Dictionary:
	close_drop_info()
	if area_info_open():
		_popup.hide()
		_popup.queue_free()
	_popup=null
	_popup_content={}
	_popup_waiting.clear()
	return {"ok":true,"closed":true}

## Another monster of the list: its row, 정보 and 획득 가능 아이템 change, the
## popup and the monster list stay.
func _pick_monster(npc_id: int) -> Dictionary:
	if _popup_moved()>12.0:return {"ok":true,"ignored_after_drag":true}
	var chosen: Dictionary=_popup_monsters.get(npc_id,{})
	if npc_id==_popup_monster or chosen.is_empty():return {"ok":true,"unchanged":true}
	var drops: Array=AREAS.drops(npc_id)
	var rows: Dictionary={"info":[],"drops":[]}
	_monster_rows(chosen,drops,rows)
	_popup_waiting=_popup_waiting.filter(func(waiting: Array) -> bool:return not rows.has(waiting[1]))
	for key: String in rows:
		var list: Dictionary=_popup_content[key]
		for child: Node in list.content.get_children():
			list.content.remove_child(child)
			child.queue_free()
		var listed: Dictionary=_popup_list(NamedTree.new(_pack),key,rows[key],list)
		if not listed.get("ok",false):return _remember(listed)
		list.scroll=0.0
		list.content.position.y=0.0
	for row: Array in _popup_content.monsters.rows:_mark_monster(row,npc_id)
	var type: Dictionary=NamedTree.locate(_popup,_popup_out,"Nd_Info/Label_Type")
	if type.get("ok",false):type.player.set_bound_text(type.offset,_type_text(chosen))
	_popup_visible(_popup,_popup_out,"Nd_Info/Label_Empty",drops.is_empty())
	_popup_monster=npc_id
	return {"ok":true,"monster":npc_id,"drops":drops.size()}

static func _mark_monster(row: Array, npc_id: int) -> void:
	for state: String in ["Btn_Normal","Btn_Pressed"]:_popup_visible(row[1],row[2],state,(state=="Btn_Pressed")==(row[0]==npc_id))

static func _popup_visible(scene: Node2D, out: Dictionary, path: String, value: bool) -> void:
	var located: Dictionary=NamedTree.locate(scene,out,path)
	if located.get("ok",false):located.player.set_bound_visible(located.offset,value)

## The rows of a monster's 정보 and 획득 가능 아이템.
func _monster_rows(chosen: Dictionary, drops: Array, rows: Dictionary) -> void:
	if not chosen.is_empty():
		for line: Array in [["레벨","Lv.%d" % int(chosen.level)],["선공","선공" if bool(chosen.aggressive) else "비선공"]]:
			rows.info.append({"member":INFO_ROW,"spec":{"Label_Title":{"role":"source_text","text":str(line[0])},"Label_Info":{"role":"source_text","text":str(line[1])},"Panel_MonsterInfo":{"input":Callable(self,"_popup_input").bind("info")}}})
	for drop: Dictionary in drops:
		var spec: Dictionary={"Label_Item":{"role":"source_text","text":str(drop.name)},"Panel":{"input":Callable(self,"_popup_input").bind("drops")},
			"Common_Slot/Btn":{"activate":Callable(self,"_drop_info").bind(int(drop.item_id))},
			"Common_Slot/Sp_IconSample":{"role":"source_asset_slot","visible":false}}
		for name: String in SLOT_EXCLUDED:spec["Common_Slot/"+name]={"exclude":true}
		rows.drops.append({"member":DROP_ROW,"item_id":int(drop.item_id),"spec":spec})

## Mounts the visible `rows` in one of the popup's lists. The item pictures and
## the rows below the view follow in settle(); the list's length and every
## row's place are known now.
func _popup_list(tree: RefCounted, key: String, rows: Array, list: Dictionary) -> Dictionary:
	list.rows=[]
	list.min=0.0
	if rows.is_empty():return {"ok":true,"rows":0}
	var height: float=float(tree.row_panel(str(rows[0].member)).size[1])
	list.min=minf(0.0,float((list.size as Vector2).y)-height*rows.size())
	var visible: int=ceili(float((list.size as Vector2).y)/maxf(1.0,height))
	for index: int in rows.size():
		if index>=visible:
			_popup_waiting.append([_popup_row.bind(tree,key,rows[index],list,index),key])
			continue
		var built: Dictionary=_popup_row(tree,key,rows[index],list,index)
		if not built.get("ok",false):return built
	return {"ok":true,"rows":rows.size()}

func _popup_row(tree: RefCounted, key: String, row: Dictionary, list: Dictionary, index: int) -> Dictionary:
	var out: Dictionary={}
	var built: Dictionary=NamedTree.new(_pack).scene_of(str(row.member),row.spec,out)
	if not built.get("ok",false):return _remember(built)
	forward_drags(built.scene,Callable(self,"_popup_input").bind(key))
	tree.add_row(list.content,str(row.member),built.scene,index,list.size)
	var mounted: Array=[row.get("npc_id",0),built.scene,out]
	list.rows.append(mounted)
	# A row that came after another monster was picked.
	if row.has("npc_id"):_mark_monster(mounted,_popup_monster)
	if row.has("item_id"):_popup_waiting.append([_popup_icon.bind(weakref(built.scene),out,int(row.item_id)),key])
	return {"ok":true}

func _popup_icon(row: WeakRef, out: Dictionary, item_id: int) -> void:
	var scene: Node2D=row.get_ref()
	if scene==null or scene.is_queued_for_deletion():return
	var icon: Dictionary=NamedTree.locate(scene,out,"Common_Slot/Sp_IconSample")
	if icon.get("ok",false):Icons.show_item(icon.player,icon.offset,Images.describe_item_class(item_id),_hud.get_ref())

func _stage_popup(mount: Node2D, area: Dictionary, monsters: Array) -> Dictionary:
	var chosen: Dictionary={}
	_popup_monsters.clear()
	for monster: Dictionary in monsters:
		_popup_monsters[int(monster.npc_id)]=monster
		if int(monster.npc_id)==_popup_monster:chosen=monster
	var drops: Array=AREAS.drops(int(chosen.npc_id)) if not chosen.is_empty() else []
	var spec: Dictionary={
		"Black_BG":{"role":"consume"},
		"Btn_Close":{"activate":Callable(self,"close_area_info")},
		"Nd_Bg/Text_Title":{"role":"source_text","text":str(area.name)},
		"Nd_List/ListView":{"input":Callable(self,"_popup_input").bind("monsters")},
		"Nd_MonsterInfo/ListView_MonsterInfo":{"input":Callable(self,"_popup_input").bind("info")},
		"Nd_DropItem/ListView_DropItem":{"input":Callable(self,"_popup_input").bind("drops")},
		"Nd_Info/Label_Type":{"role":"source_text","text":_type_text(chosen)},
		"Nd_Info/Label_Empty":{"visible":drops.is_empty()},
	}
	var out: Dictionary={}
	var tree: RefCounted=NamedTree.new(_pack)
	var built: Dictionary=tree.scene_of(INFO,spec,out)
	if not built.get("ok",false):return _remember(built)
	var next: Node2D=built.scene
	var lists: Dictionary={}
	for pair: Array in [["monsters","Nd_List/ListView"],["info","ListView_MonsterInfo"],["drops","ListView_DropItem"]]:
		var located: Dictionary=NamedTree.locate(next,out,str(pair[1]))
		var node: Variant=located.player.source_nodes.get(located.offset) if located.get("ok",false) else null
		var content: Variant=node.get_meta("source_list_content",null) if is_instance_valid(node) and node.has_meta("source_list_content") else null
		if not content is Node2D:
			next.free()
			return _remember({"ok":false,"code":"source_map_area_info_list_missing","list":pair[0]})
		lists[pair[0]]={"content":content,"size":NamedTree.list_size(out,_pack,POPUP,str(pair[1])),"scroll":0.0,"min":0.0,"moved":0.0}
	_popup_waiting.clear()
	var rows: Dictionary={"monsters":[],"info":[],"drops":[]}
	for monster: Dictionary in monsters:
		var picked: bool=int(monster.npc_id)==_popup_monster
		var text: String="%s Lv.%d" % [str(monster.name),int(monster.level)] if int(monster.level)>0 else str(monster.name)
		var row_spec: Dictionary={"Panel":{"input":Callable(self,"_popup_input").bind("monsters")}}
		for state: String in ["Btn_Normal","Btn_Pressed"]:
			row_spec[state]={"visible":(state=="Btn_Pressed")==picked,"activate":Callable(self,"_pick_monster").bind(int(monster.npc_id))}
			row_spec[state+"/Label_"+state.trim_prefix("Btn_")]={"role":"source_text","text":text}
			# Day/night spawn is not resolved here: the day mark stays.
			row_spec[state+"/Nd_Time/Img_Night"]={"visible":false}
		rows.monsters.append({"member":MONSTER_ROW,"npc_id":int(monster.npc_id),"spec":row_spec})
	_monster_rows(chosen,drops,rows)
	for key: String in rows:
		var listed: Dictionary=_popup_list(tree,key,rows[key],lists[key])
		if not listed.get("ok",false):
			next.free()
			return _remember(listed)
	var previous: Node2D=_popup
	next.z_index=160
	mount.add_child(next)
	_popup=next
	_popup_out=out
	_popup_content=lists
	if is_instance_valid(previous) and not previous.is_queued_for_deletion():
		previous.hide()
		previous.queue_free()
	return _remember({"ok":true,"area_info":true,"area_id":int(area.area_id),"monsters":monsters.size(),"selected_monster":_popup_monster,"drops":drops.size(),"approximation":AREAS.APPROXIMATION})

func _drop_info(item_class_id: int) -> Dictionary:
	if _popup_moved()>12.0:return {"ok":true,"ignored_after_drag":true}
	var shown: Dictionary=preload("res://scripts/ui/original_ui/source_reward_item_info.gd").toggle(_hud.get_ref(),item_class_id)
	_drop_shown=shown.get("handled",false) and not shown.get("closed",false)
	return shown

## The item information a drop's slot opened: the next touch, and the popup
## itself when it closes, put it away. True when there was one.
var _drop_shown: bool=false
func close_drop_info() -> bool:
	var hud: Object=_hud.get_ref() if _drop_shown and _hud!=null else null
	_drop_shown=false
	var controller: Variant=hud.get("original_main_ui_controller") if hud!=null else null
	if not is_instance_valid(controller) or not controller.item_tooltip_is_open():return false
	controller.close_item_tooltip()
	return true

static func _type_text(monster: Dictionary) -> String:
	if monster.is_empty():return ""
	if bool(monster.get("boss",false)):return "보스형"
	return "선공형" if bool(monster.get("aggressive",false)) else "일반형"

func _popup_moved() -> float:
	var moved: float=0.0
	for key: String in _popup_content:moved=maxf(moved,float(_popup_content[key].moved))
	return moved

func _popup_input(event: InputEvent, key: String) -> void:
	var list: Dictionary=_popup_content.get(key,{})
	if list.is_empty() or not is_instance_valid(list.content):return
	if event is InputEventScreenTouch:
		if event.pressed:list.moved=0.0
		return
	if not event is InputEventScreenDrag:return
	var delta: float=event.relative.y
	var scale_y: float=absf((list.content as Node2D).get_global_transform_with_canvas().get_scale().y)
	if scale_y>0.0:delta/=scale_y
	list.moved=float(list.moved)+absf(delta)
	list.scroll=clampf(float(list.scroll)+delta,float(list.min),0.0)
	(list.content as Node2D).position.y=float(list.scroll)

## The 지역 정보 popup's live original buttons (empty while it is closed)
## for a touch at `point`, the front one first. MapInfoScene's rearmost button
## is the whole dimmed screen: a touch beside the popup closes it, one on the
## popup never does.
func popup_buttons(point: Vector2=Vector2.INF) -> Array:
	var found: Array=[]
	if not area_info_open():return found
	collect_buttons(_popup,found)
	found.reverse()
	if point.is_finite() and _popup_has(point):found.pop_back()
	return found

func _popup_has(point: Vector2) -> bool:
	var frame: Dictionary=NamedTree.locate(_popup,_popup_out,"Nd_Bg/Bg")
	var node: Variant=frame.player.source_nodes.get(frame.offset) if frame.get("ok",false) else null
	return is_instance_valid(node) and node.has_meta("source_image") and SourceButton._control_contains(node.get_meta("source_image"),point)

## A finger between the buttons of a popup list scrolls that list.
var _popup_touched: String=""
func popup_touch(event: InputEvent) -> void:
	if event is InputEventScreenTouch and event.pressed:
		_popup_touched=""
		for key: String in _popup_content:
			var view: Node=_popup_content[key].content
			while view!=null and not view is Control:view=view.get_parent()
			if view!=null and SourceButton._control_contains(view,event.position):_popup_touched=key
	if not _popup_touched.is_empty():_popup_input(event,_popup_touched)

static func collect_buttons(node: Node, found: Array) -> void:
	if node.has_meta("source_button"):
		# A star overlaps its full-row selection button. Give it the same
		# priority under native touch that its frontmost Control has for mouse.
		if node.name==STAR_NAME:found.push_front(node.get_meta("source_button"))
		else:found.append(node.get_meta("source_button"))
	for child: Node in node.get_children():collect_buttons(child,found)

## --- Helpers ---------------------------------------------------------------------

func _player_area() -> Dictionary:
	return home_area() if _world_id==_home_world else {}

## The area of the open World the player stands in, whatever World is shown.
func home_area() -> Dictionary:
	var world: Node=_world()
	var field: Object=_field.get_ref() if _field!=null else null
	if world==null or field==null or _land_id<0:return {}
	var coordinates: Variant=field.get("coordinates")
	var player: Variant=world.get("player")
	if coordinates==null or not is_instance_valid(player):return {}
	var source: Vector2=coordinates.to_source(player.global_position)
	return AREAS.nearest(_home_world,_land_id,source) if source.is_finite() else {}

## --- NPC filters -------------------------------------------------------------

static func npc_kind(npc: Dictionary) -> String:
	var actions: Variant=npc.get("source523_actions",[])
	var name: String=str(npc.get("name",""))
	if actions is Array and (actions.has("shop") or actions.has("buyback")):return "shop"
	if actions is Array and actions.has("warehouse"):return "warehouse"
	if (actions is Array and actions.has("restore")) or name.contains("신녀"):return "priest"
	return "etc"

func toggle_npc_filter(key: String) -> Dictionary:
	if not NPC_FILTERS.has(key):return {"ok":false}
	npc_shown[key]=not bool(npc_shown.get(key,false))
	var player: Object=_area_player.get_ref() if _area_player!=null else null
	if player!=null:
		for state: String in ["On","Off"]:
			var offset: int=_offset("CheckBox_Area/Btn_%s_%s" % [NPC_FILTERS[key],state])
			if offset>=0:player.set_bound_visible(offset,(state=="On")==bool(npc_shown[key]))
	var drawn: Dictionary=refresh_npc_markers()
	return {"ok":true,"filter":key,"shown":npc_shown[key],"markers":drawn.get("markers",0)}

## Redraws the NPC markers on the displayed map picture (on a filter change
## and when a World's picture is applied; never per frame).
func refresh_npc_markers(sprite: Sprite2D=null) -> Dictionary:
	npc_markers=[]
	if sprite==null:
		var player: Object=_area_player.get_ref() if _area_player!=null else null
		var owner: Variant=player.get("source_nodes").get(44440) if player!=null else null
		var found: Variant=owner.get_meta("source_sprite") if is_instance_valid(owner) and owner.has_meta("source_sprite") else null
		sprite=found if found is Sprite2D else null
	if sprite==null:return {"ok":false,"code":"source_map_area_tab_map_sprite_missing"}
	var old: Node=sprite.get_node_or_null(NodePath(String(NPC_MARKERS)))
	if old!=null:
		sprite.remove_child(old)
		old.queue_free()
	var field: Object=_field.get_ref() if _field!=null else null
	if sprite.texture==null or field==null or not field.get("data") is Dictionary or _zoom<=0 or _world_id!=_home_world:return {"ok":true,"markers":0}
	var coordinates: Variant=field.get("coordinates")
	var layer:=Node2D.new()
	layer.name=NPC_MARKERS
	var rect: Rect2=sprite.get_rect()
	for npc: Variant in field.data.get("npc_spawn",[]):
		if not npc is Dictionary or not (npc.get("position") is Array) or (npc.position as Array).size()!=2:continue
		var kind: String=npc_kind(npc)
		if not bool(npc_shown.get(kind,false)):continue
		var pixel: Vector2=MAP_IMAGES.image_pixel(coordinates,_world_id,Vector2(float(npc.position[0]),float(npc.position[1])))
		if not pixel.is_finite() or not Rect2(Vector2.ZERO,rect.size).has_point(pixel):continue
		var texture: Texture2D=_npc_texture(kind)
		if texture==null:continue
		var icon:=Sprite2D.new()
		icon.texture=texture
		icon.material=SourceMaterial.original_default(texture)
		icon.scale=Vector2.ONE*NPC_MARKER_SCALE
		icon.position=rect.position+pixel
		layer.add_child(icon)
		npc_markers.append({"kind":kind,"name":str(npc.get("name","")),"pixel":pixel})
	sprite.add_child(layer)
	return {"ok":true,"markers":npc_markers.size()}

func _npc_texture(kind: String) -> Texture2D:
	if not _npc_textures.has(kind):
		var ref: Dictionary={"path":"Com_Icn_Map_%sOn.png" % NPC_FILTERS[kind],"plistFile":"UI_Resource/Atlas_Common.plist","resourceType":1}
		_npc_textures[kind]=_pack.texture(ref,true) if _pack!=null else null
	return _npc_textures[kind]

static func _land_of(field: Object) -> int:
	if field==null:return -1
	var data: Variant=field.get("data")
	if data is Dictionary and (data as Dictionary).has("source_land_id"):return int(data.source_land_id)
	var definition: Variant=field.get("definition")
	if definition is Dictionary and definition.has("source_map_id"):return int(definition.source_map_id)
	return -1

static func _number(value: int) -> String:
	var digits: String=str(absi(value))
	var grouped: String=""
	while digits.length()>3:
		grouped=","+digits.right(3)+grouped
		digits=digits.left(digits.length()-3)
	return ("-" if value<0 else "")+digits+grouped

func _remember(result: Dictionary) -> Dictionary:
	last_result=result.duplicate(true)
	return result
