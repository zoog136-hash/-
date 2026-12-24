extends RefCounted
## The original 523 텔레포트 tab (Map_All frame + Map_Tab_Teleport) for the
## existing 지역 이동 window: destination rows (Map_List_Button: name,
## Lv.N ~, lock under the level), the selected destination's title, the
## 텔레포트 비용 and 이동하기. Destinations, levels, prices, the refusal reason
## and the move stay with the existing owners (world.maps, current523_map_teleport,
## hud.npc_teleport_requested → world._npc_teleport_requested).
## The 던전 tab is the 오만의 탑 button (TWILIGHT 근사): it opens the original
## 오만의 탑 리스트 (source_main_oman_tower_window) over this window.
## Left inert or empty (no rule here): the other map tabs, the destination
## preview picture, 전체 / 즐겨찾기 목록 and bookmarks, 세율, every effect.
## The authored Hadin portrait, name and line stay as the tab authors them.
const NamedTree=preload("res://scripts/ui/original_ui/source_main_named_tree.gd")
## On an original 523 Land: the original UIMapArea / LandTeleport destinations.
const MAP_TELEPORT=preload("res://scripts/maps/current523_map_teleport.gd")
const OmanTower=preload("res://scripts/ui/original_ui/source_main_oman_tower_window.gd")
const OMAN_TRAVEL=preload("res://scripts/maps/current523_oman_travel.gd")
const ALL="UI/Map/Map_All.csb"
const TAB="UI/Map/Map_Tab_Teleport.csb"
const ROW="UI/Map/Map_List_Button.csb"
const REQUIRED: Array[String]=[ALL,TAB,ROW]
## Map_All roots this window mounts: frame, top menu, tab bar, teleport tab.
const ROOTS: Array[int]=[32176,29168,9052,31108]
## Map_All_Layout in MapScene (600, 337.5).
const LAYOUT_POSITION=Vector2(600.0,-337.5)
const P_TAB="Map_Tab_Teleport/Map_Tab_Teleport/"
## Com_Icn_Adena of Atlas_Common (the atlas of the authored Com_Icn_Gem).
const ADENA_ICON={"path":"Com_Icn_Adena.png","plistFile":"UI_Resource/Atlas_Common.plist","resourceType":1}
## Com_Icn_Gem of Atlas_Common: the 다이아 price of a 하딘 row.
const GEM_ICON={"path":"Com_Icn_Gem.png","plistFile":"UI_Resource/Atlas_Common.plist","resourceType":1}
## Map_Tab_Teleport's opening clip (frames 5-45).
const INTRO_CLIP: String="NPC_On"
const OTHER_TABS: Array[String]=["Btn_World","Btn_Island","Btn_Aden","Btn_Dungeon","Btn_Siege"]
const ROW_OVERSCAN: int = 1
const OMAN_ROW: String="oman_tower"
signal closed(arrived: bool)
var _pack: RefCounted
var _tree: RefCounted
var _hud: WeakRef
var _world: WeakRef
var _parent: WeakRef
var _scene: Node2D
var _selected: String=""
var _content: Node2D
var _rows: Array[Dictionary] = []
var _row_scenes: Dictionary = {}
var _list_size: Vector2
var _row_height: float = 0.0
var _scroll: float=0.0
var _scroll_min: float=0.0
var _drag: bool=false
var _moved: float=0.0
var _travel_pending: bool = false
var _hadin_only: bool = false
var _last_out: Dictionary={}
var last_result: Dictionary={}

func configure(pack: RefCounted, hud: Node) -> Dictionary:
	for member: String in REQUIRED:
		if not pack.manifest.get("scenes",{}).has(member):return {"ok":false,"handled":false,"code":"source_teleport_window_member_missing","member":member}
	var scope: Variant=pack.manifest.get("node_scopes",{}).get(ALL)
	if scope is Array:
		for offset: int in ROOTS:
			if not (scope as Array).has(offset):return {"ok":false,"handled":false,"code":"source_teleport_window_member_missing","member":ALL}
	_pack=pack
	_tree=NamedTree.new(pack,{ALL:ROOTS})
	_hud=weakref(hud)
	return {"ok":true,"configured":true}

func is_open() -> bool:
	return is_instance_valid(_scene) and not _scene.is_queued_for_deletion()

func open(parent: Node, world: Node, hadin_only: bool=false) -> Dictionary:
	if not is_instance_valid(parent) or not is_instance_valid(world):return _fail("source_teleport_window_host_unavailable")
	if hadin_only and not source523(world):return _fail("source_teleport_window_hadin_requires_original_map")
	_parent=weakref(parent)
	_world=weakref(world)
	_hadin_only=hadin_only
	_selected=""
	_scroll=0.0
	return _stage()

func refresh() -> Dictionary:
	return _stage() if is_open() and not _travel_pending else {"ok":true,"handled":false}

func close() -> void:
	var previous: Node2D=_scene
	_scene=null
	_content=null
	_rows.clear()
	_row_scenes.clear()
	if is_instance_valid(previous) and not previous.is_queued_for_deletion():
		previous.hide()
		previous.queue_free()

func selected() -> String:
	return _selected

func node_keys() -> Dictionary:
	return _last_out

## The existing 지역 이동 destinations. On an
## original 523 Land the old map list does not apply (those maps are not the
## 523 world): the original UIMapArea teleport rows are listed instead.
static func source523(world: Node) -> bool:
	return world!=null and world.has_method("current523_aden_source_active") and bool(world.call("current523_aden_source_active"))

static func destinations(world: Node) -> Array[Dictionary]:
	var rows: Array[Dictionary]=[]
	if source523(world):
		for row: Dictionary in MAP_TELEPORT.destinations():
			rows.append({"id":str(row.id),"name":str(row.name),"min_level":int(row.min_level),"max_level":int(row.get("max_level",0)),"price":int(row.price),"type_id":int(row.type_id),"currency_id":int(row.get("currency_id",MAP_TELEPORT.ADENA))})
		return rows
	# Without the 523 Aden play mode no destination is offered (old maps are
	# never listed: user rule 2026-12-08).
	return rows

func _quote(world: Node, map_id: String) -> Dictionary:
	if MAP_TELEPORT.is_destination_id(map_id):return MAP_TELEPORT.quote(world,map_id)
	return {"ok":false,"reason":"원본 523 순간이동 목적지가 아닙니다"}

## --- Stage ------------------------------------------------------------------

func _stage() -> Dictionary:
	var parent: Object=_parent.get_ref() if _parent!=null else null
	var world: Node=_world.get_ref() if _world!=null else null
	if parent==null or world==null:return _fail("source_teleport_window_host_unavailable")
	var rows: Array[Dictionary]=destinations(world)
	if _hadin_only:
		var marked: Dictionary=marked_areas()
		var others: Array[Dictionary]=rows.filter(func(row: Dictionary) -> bool:return not _gem(row) and not marked.has(str(row.id)))
		rows=rows.filter(_gem)
		rows.append_array(others)
	# 오만의 탑 (TWILIGHT 근사): its row opens the original 오만의 탑 리스트, whose
	# floor picks select that destination here.
	if _oman_available():rows.push_front({"id":OMAN_ROW,"name":"오만의 탑","min_level":1,"max_level":0,"price":0,"type_id":4,"currency_id":MAP_TELEPORT.ADENA})
	var chosen: Dictionary={}
	for row: Dictionary in rows:
		if row.id==_selected:chosen=row
	if chosen.is_empty() and not rows.is_empty() and not _hadin_only:
		chosen=rows[1 if rows[0].id==OMAN_ROW and rows.size()>1 else 0]
		_selected=str(chosen.id)
	var quote: Dictionary=_quote(world,_selected) if not chosen.is_empty() else {}
	var out: Dictionary={}
	var built: Dictionary=_tree.scene_of(ALL,_spec(world,chosen,quote),out)
	if not built.get("ok",false):
		last_result=built
		return built
	var next: Node2D=built.scene
	# 하딘 (다이아) rows show the pack's Com_Icn_Gem (the tab's authored icon).
	var paid: bool=_price_icon(next,out,GEM_ICON if _gem(chosen) else ADENA_ICON)
	var list: Dictionary=NamedTree.locate(next,out,P_TAB+"ListView_Button")
	var node: Variant=list.player.source_nodes.get(list.offset) if list.get("ok",false) else null
	var content: Variant=node.get_meta("source_list_content",null) if is_instance_valid(node) and node.has_meta("source_list_content") else null
	if not content is Node2D:
		next.free()
		return _fail("source_teleport_window_list_content_missing")
	var size: Vector2=NamedTree.list_size(out,_pack,TAB,"Map_Tab_Teleport/ListView_Button")
	var row_height: float = float(_tree.row_panel(ROW).size[1])
	if size.y <= 0.0 or row_height <= 0.0:
		next.free()
		return _fail("source_teleport_window_list_geometry_missing")
	var scroll_min: float = minf(0.0,size.y-row_height*rows.size())
	var scroll: float = clampf(_scroll,scroll_min,0.0)
	var row_scenes: Dictionary = {}
	var mounted: Dictionary = _mount_rows(world,content,rows,row_scenes,size,_visible_rows(rows.size(),scroll,size.y,row_height))
	if not mounted.get("ok",false):
		next.free()
		last_result=mounted
		return mounted
	var previous: Node2D=_scene
	_intro(next,out,not is_instance_valid(previous) or previous.is_queued_for_deletion())
	next.position=LAYOUT_POSITION
	parent.add_child(next)
	next.z_index=150
	_scene=next
	_last_out=out
	_content=content
	_rows=rows
	_row_scenes=row_scenes
	_list_size=size
	_row_height=row_height
	_scroll_min=scroll_min
	_scroll=scroll
	content.position.y=_scroll
	if is_instance_valid(previous) and not previous.is_queued_for_deletion():
		previous.hide()
		previous.queue_free()
	last_result={"ok":true,"handled":true,"member":ALL,"destinations":rows.size(),"selected":_selected,"quote_ok":quote.get("ok",false),"quote_reason":str(quote.get("reason","")),"adena_icon":paid}
	return last_result

static func _visible_rows(count: int, scroll: float, height: float, row_height: float) -> Vector2i:
	var top: float = -scroll
	return Vector2i(maxi(0,floori(top/row_height)-ROW_OVERSCAN),mini(count,ceili((top+height)/row_height)+ROW_OVERSCAN))

## Keep the authored row index, clipping and bindings while mounting only
## the viewport range. A bad row leaves the previous view and hits in place.
func _mount_rows(world: Node, content: Node2D, rows: Array[Dictionary], mounted: Dictionary, size: Vector2, span: Vector2i) -> Dictionary:
	var prepared: Dictionary = {}
	for index: int in range(span.x,span.y):
		if mounted.has(index): continue
		var built: Dictionary = _row(world,rows[index])
		if not built.get("ok",false):
			for unused: Node2D in prepared.values(): unused.free()
			return built
		prepared[index]=built.scene
	for index: int in mounted.keys():
		if index >= span.x and index < span.y: continue
		var previous: Node2D = mounted[index]
		mounted.erase(index)
		previous.hide()
		previous.queue_free()
	for index: int in prepared:
		_tree.add_row(content,ROW,prepared[index],index,size)
		mounted[index]=prepared[index]
	return {"ok":true}

func _spec(world: Node, chosen: Dictionary, quote: Dictionary) -> Dictionary:
	var spec: Dictionary={}
	spec["FullFrameType_A/Fx_Img_BG_Particle"]={"exclude":true}
	spec["Nd_TopMenu/Btn_Close"]={"activate":Callable(self,"_close_requested")}
	spec["Nd_TabMenu/Btn_Teleport_On"]={"visible":true}
	spec["Nd_TabMenu/Btn_Teleport_Off"]={"visible":false}
	# Over the map the other tabs lead back to it; a teleport NPC has no map.
	for name: String in OTHER_TABS:
		spec["Nd_TabMenu/"+name+"_On"]={"visible":false}
		spec["Nd_TabMenu/"+name+"_Off"]={"visible":_hadin_only,"activate":Callable(self,"_map_tab").bind(name.trim_prefix("Btn_"))}
	spec["Map_Tab_Teleport"]={"visible":true}
	spec[P_TAB+"Nd_Gradation/Fx_Img_BG_Particle"]={"exclude":true}
	for name: String in ["Nd_Preview","Fx_Teleport_Open","Nd_Npc/Nd_Spine","Btn_CheckBox","Nd_Tax","Label_Message"]:spec[P_TAB+name]={"exclude":true}
	spec[P_TAB+"ListView_Button"]={"input":Callable(self,"_list_input")}
	var has: bool=not chosen.is_empty()
	var ok: bool=quote.get("ok",false)
	spec[P_TAB+"Nd_Title"]={"visible":has}
	spec[P_TAB+"Nd_Title/Label"]={"role":"source_text","text":str(chosen.get("name",""))}
	spec[P_TAB+"Teleport_Enabled"]={"visible":has and ok}
	spec[P_TAB+"Teleport_Enabled/Payment/Label"]={"role":"source_text","text":_number(int(chosen.get("price",0)))}
	spec[P_TAB+"Teleport_Enabled/Payment/Icon"]={"role":"source_asset_slot","visible":false}
	spec[P_TAB+"Teleport_Enabled/Btn_Teleport"]={"activate":Callable(self,"_teleport_input")}
	spec[P_TAB+"Teleport_Disabled"]={"visible":has and not ok,"title":str(quote.get("reason","")),"activate":Callable(self,"_teleport_input")}
	return spec

## The tab's own NPC_On clip fades in Hadin (Nd_Npc), the 텔레포트 비용 and
## 이동하기 (Teleport_Enabled / Teleport_Disabled: Alpha 0 at frame 5 -> 255 at
## 25). Unplayed, its first key left them at alpha 0: the button and the price
## were invisible (user report 2026-11-20 "하딘의 텔레포트도 안되고"). The
## first opening plays it; a rebuild for another row shows its end state.
func _intro(scene: Node2D, out: Dictionary, opening: bool) -> void:
	var located: Dictionary=NamedTree.locate(scene,out,P_TAB+"Teleport_Enabled")
	var player: Variant=located.get("player") if located.get("ok",false) else null
	if not is_instance_valid(player) or not player.has_method("play"):return
	if not player.play(INTRO_CLIP,false).get("ok",false):return
	if opening:return
	for clip: Dictionary in player.source_tree.get("animationList",[]):
		if str(clip.get("name",""))==INTRO_CLIP:
			player.seek_frame(float(clip.endIndex))
			player.stop()

static func _gem(row: Dictionary) -> bool:
	return int(row.get("currency_id",MAP_TELEPORT.ADENA))==MAP_TELEPORT.GEM

func _row(world: Node, row: Dictionary) -> Dictionary:
	var chosen: bool=str(row.id)==_selected
	# MaxLevel (Prerequisite type 2): above it the destination is locked too.
	var locked: bool=int(world.get("level"))<int(row.min_level) or (int(row.get("max_level",0))>0 and int(world.get("level"))>int(row.max_level))
	var spec: Dictionary={"Panel":{"input":Callable(self,"_list_input")}}
	for state: String in ["Btn_Normal","Btn_Pressed"]:
		spec[state]={"visible":(state=="Btn_Pressed")==chosen,"activate":Callable(self,"_select").bind(str(row.id))}
		spec[state+"/Label"]={"role":"source_text","text":str(row.name)}
		# The client picks Base / Dungeon / Field / Village per map type: the
		# original UIMapAreaType (3 Village, 4 Dungeon, 5 Field) when the row
		# has one, else the neutral Base frame.
		var frame_name: String={3:"Img_Village",4:"Img_Dungeon",5:"Img_Field"}.get(int(row.get("type_id",0)),"Img_Base")
		for frame: String in ["Img_Base","Img_Dungeon","Img_Field","Img_Village"]:spec[state+"/Nd_Bg/"+frame]={"visible":frame==frame_name}
	# The bookmark star is not packed (no bookmark rule here).
	spec["Btn_CheckBox"]={"exclude":true}
	spec["Label_Lv"]={"role":"source_text","text":("Lv.%d ~ %d" % [int(row.min_level),int(row.max_level)]) if int(row.get("max_level",0))>0 else ("Lv.%d ~" % int(row.min_level))}
	spec["Nd_Lock"]={"visible":locked}
	var built: Dictionary=_tree.scene_of(ROW,spec,{})
	if not built.get("ok",false):return built
	return {"ok":true,"scene":built.scene}

## 텔레포트 비용 of an Adena row: the original Adena picture of the pack
## takes the authored diamond's place (a 하딘 row is paid in 다이아 and keeps it).
func _price_icon(root: Node2D, out: Dictionary, icon: Dictionary) -> bool:
	var located: Dictionary=NamedTree.locate(root,out,P_TAB+"Teleport_Enabled/Payment/Icon")
	if not located.get("ok",false):return false
	var texture: Texture2D=_pack.texture(icon,true)
	if texture==null:return false
	var picture: Dictionary={"ok":true,"texture":texture,"status":"original_ui_pack_atlas_frame","provenance":{"member":{"path":"UI/"+str(icon.plistFile).replace(".plist",".png"),"format":"PNG","atlas":"UI/"+str(icon.plistFile),"frame":str(icon.path)},"pack_manifest_sha256":str(_pack.manifest_sha256)}}
	if not located.player.set_bound_source_visual_result(located.offset,picture).get("ok",false):return false
	return located.player.set_bound_visible(located.offset,true).get("ok",false)

## --- Actions -----------------------------------------------------------------

func _list_input(event: InputEvent) -> void:
	if _travel_pending or not is_instance_valid(_content):return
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
	var scroll: float = clampf(_scroll+delta,_scroll_min,0.0)
	var span: Vector2i = _visible_rows(_rows.size(),scroll,_list_size.y,_row_height)
	if span != _visible_rows(_rows.size(),_scroll,_list_size.y,_row_height):
		var world: Node = _world.get_ref() if _world!=null else null
		if world==null or not _mount_rows(world,_content,_rows,_row_scenes,_list_size,span).get("ok",false): return
	_scroll=scroll
	_content.position.y=_scroll

func _controller() -> Object:
	var hud: Node=_hud.get_ref() if _hud!=null else null
	var controller: Variant=hud.get("original_main_ui_controller") if hud!=null else null
	return controller if is_instance_valid(controller) and controller.has_method("try_open_overlay_window") else null

## The map's own 텔레포트 tab: 하딘's rows, then every destination without a
## marker of its own on the world picture. The area tab lists the current World
## only, and the teleport NPCs that used to open the whole list go to their own
## original destination now, so each place stays one trip away from anywhere.
static func marked_areas() -> Dictionary:
	var areas: Dictionary={}
	for shortcut: Dictionary in MAP_TELEPORT.DEF.rows("UIMapShortcut"):areas[MAP_TELEPORT.ID_PREFIX+str(int(shortcut.get("AreaID",0)))]=true
	return areas

func _oman_available() -> bool:
	var world: Node=_world.get_ref() if _world!=null else null
	var controller: Object=_controller()
	return controller!=null and controller.feature_window_available("oman_tower") and not OmanTower.floors(world).is_empty()

func _map_tab(name: String) -> Dictionary:
	if _travel_pending:return {"ok":true,"busy":true}
	var controller: Object=_controller()
	_close_requested()
	return controller.world_map_tab(name) if controller!=null else _fail("source_teleport_window_map_unavailable")

func _open_oman() -> Dictionary:
	var controller: Object=_controller()
	if controller==null:return _fail("source_teleport_window_oman_unavailable")
	return controller.try_open_overlay_window("oman_tower",[Callable(self,"_select_oman")])

## A floor picked in the 오만의 탑 리스트: selected here (price, level, 이동하기).
func _select_oman(map_id: String) -> Dictionary:
	_moved=0.0
	if map_id.begins_with(OMAN_TRAVEL.PREFIX): return _source_oman_selected(map_id)
	_selected=map_id
	return _stage() if is_open() else {"ok":true,"handled":false}

func _source_oman_selected(map_id: String) -> Dictionary:
	var world: Node=_world.get_ref() if _world!=null else null
	var hud: Node=_hud.get_ref() if _hud!=null else null
	if not source523(world) or hud==null:return _fail("source_oman_tower_unavailable")
	if map_id==OMAN_TRAVEL.LOBBY:
		var quote: Dictionary=world.competition523_quote(OMAN_TRAVEL.ENTRANCE)
		if not quote.get("ok",false):
			hud.show_message(str(quote.get("reason","입구 이동 불가")))
			return {"ok":false,"handled":true}
		hud.confirm_source_action(str(OMAN_TRAVEL.entrance().label),"%s 아데나" % _number(int(quote.row.tariff.TeleportCost)),"입구 이동",func(_amount: int) -> void:
			var entered: Dictionary=await world.run_dungeon_loading(Callable(world,"competition523_enter_loading").bind(OMAN_TRAVEL.ENTRANCE,quote.ticket))
			hud.show_message(str(entered.get("reason","입구로 이동할 수 없습니다")))
			if entered.get("ok",false) and is_open():_close_requested(true))
		return {"ok":true,"handled":true}
	for floor: Dictionary in OMAN_TRAVEL.floors():
		if str(floor.map_id)!=map_id:continue
		var reference: String=OMAN_TRAVEL.owned_travel_item(world,int(floor.land_id))
		if reference.is_empty():
			hud.show_message("%s 이동 주문서 또는 이동 부적이 필요합니다." % str(floor.label))
			return {"ok":false,"handled":true}
		var item: String=preload("res://scripts/ui/source523_item_identity.gd").clean_message(str(world._parse_enhancement_target(reference).name))
		hud.confirm_source_action("오만의 탑 "+str(floor.label),item+" 사용","이동하기",func(_amount: int) -> void:
			await world._activate_inventory_input(reference)
			if int(world.orim_current_land().get("land_id",-1))==int(floor.land_id) and is_open():_close_requested(true))
		return {"ok":true,"handled":true}
	return _fail("source_oman_tower_destination_required")

func _select(map_id: String) -> Dictionary:
	if _travel_pending or _moved>12.0:return {"ok":true,"ignored_after_drag":true}
	if map_id==OMAN_ROW:return _open_oman()
	_selected=map_id
	return _stage()

func _teleport_input() -> Dictionary:
	_teleport_requested_impl(true)
	return {"ok":true}


func _teleport_requested() -> Dictionary:
	return call("_teleport_requested_impl",false)


func _teleport_requested_impl(loading: bool) -> Dictionary:
	if _travel_pending: return {"ok":false,"busy":true}
	var world: Node=_world.get_ref() if _world!=null else null
	var hud: Node=_hud.get_ref() if _hud!=null else null
	if world==null or hud==null or _selected.is_empty():return _fail("source_teleport_window_destination_required")
	var target: String=_selected
	var original: bool = MAP_TELEPORT.is_destination_id(target)
	var use_travel_owner: bool = original and loading and world.has_method("current523_map_teleport_loading")
	if not use_travel_owner:
		var quote: Dictionary=_quote(world,target)
		if not quote.get("ok",false):
			if hud.has_method("show_message"):hud.call("show_message",str(quote.get("reason","")))
			return {"ok":false,"reason":str(quote.get("reason",""))}
	if original:
		# The original travel owner reads the fresh quote on confirmation and
		# saves the debit with arrival. Selection still supplies the preview.
		_travel_pending=true
		var previous: Node2D=_scene
		var result: Dictionary
		if use_travel_owner: result = await world.call("current523_map_teleport_loading",target)
		else: result = world.call("current523_map_teleport",target)
		_travel_pending=false
		if is_instance_valid(hud) and hud.has_method("show_message"):hud.call("show_message",str(result.get("reason","")))
		if is_open() and _scene==previous:
			if result.get("ok",false):_close_requested(true)
			else:_stage()
		return {"ok":bool(result.get("ok",false)),"handled":true,"requested":target,"moved":bool(result.get("ok",false)),"result":result}
	# The existing move: the world rechecks, moves and debits.
	hud.emit_signal("npc_teleport_requested",target)
	var moved: bool=str(world.get("active_map_id"))==target
	# Arrived: the window closes like the existing panel's move; refused or
	# failed: the world's message stays and the window shows the new state.
	if moved:_close_requested(true)
	elif is_open():_stage()
	return {"ok":true,"requested":target,"moved":moved}

func _close_requested(arrived: bool=false) -> Dictionary:
	close()
	closed.emit(arrived)
	return {"ok":true,"closed":true}

static func _number(value: int) -> String:
	var digits: String=str(absi(value))
	var grouped: String=""
	while digits.length()>3:
		grouped=","+digits.right(3)+grouped
		digits=digits.left(digits.length()-3)
	return ("-" if value<0 else "")+digits+grouped

static func _fail(code: String) -> Dictionary:
	return {"ok":false,"handled":false,"code":code}
