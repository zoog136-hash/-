extends RefCounted
## The original 523 창고 window: Storage_All (frame, 창 고 / 맡기기 title,
## close) with the 창고 grid (Storage_AccountInvGridMode, left) and the 소지품
## grid (Storage_Inventory, right), each listing four items per
## Inventory_Slot_Set line with the 전체 / 장비 / (소모) / 기타 tabs.
## The 소지품 grid of the client names QuickSlotEdit_SlotSet, absent from the
## 523 client; by the user's decision (A안) it shows the same Inventory_Slot_Set
## lines as the 창고 grid. Rows, rules and transfers stay with the existing
## warehouse screen (renewal_warehouse). A tapped item goes into the cart
## (source_storage_cart.gd): 소지품 items to be stored, 창고 items to be taken
## out, never both ("맡기기 모드로 변경되었습니다."). 모두 맡기기 / 모두 찾기 moves
## what the cart holds.
## 일괄 찾기 moves up to 40 rows, 일괄 보관 the current tab after one question
## (TWILIGHT 근사). Every whole row goes in one save (warehouse_batch.gd); locked
## rows stay, and it stops at the first row the world refuses.
## Only the lines in view are drawn, as in the merchant window
## (source_main_store_window): 300 kinds on both sides built 19,000 nodes and
## took seconds at every opening, tab change and move. A scroll draws what it
## reveals inside its own event. Unlike there, a line out of view is freed and
## nothing is kept for the next opening (memory). Tab changes and refreshes
## redraw only the lines whose content differs.
## Without the cart's original layout a tapped item is asked and moved alone,
## and 모두 맡기기 / 모두 찾기 move the tab.
## Left out (no rule here): 자동 보관 (재료 / 커스텀) and its settings, list mode,
## 이동 / 정렬, help, tooltips and every effect layer.
const HELD_TRADE=preload("res://scripts/quests/quest_held_trade523.gd")
const NamedTree=preload("res://scripts/ui/original_ui/source_main_named_tree.gd")
const SourceImages=preload("res://scripts/ui/source523_image_assets.gd")
const NativeIcons=preload("res://scripts/ui/original_ui/source_native_icon_scenes.gd")
const STACK=preload("res://scripts/loot/current523_native_stack.gd")
const BATCH=preload("res://scripts/warehouse/warehouse_batch.gd")
const Cart=preload("res://scripts/ui/original_ui/source_storage_cart.gd")
const Calculator=preload("res://scripts/ui/original_ui/source_main_calculator.gd")
const IDENTITY=preload("res://scripts/ui/source523_item_identity.gd")
const AMOUNT=preload("res://scripts/ui/korean_amount.gd")
const TEXTS=preload("res://scripts/ui/use_refusal_text.gd")
const MODE_NAME={"bag":["UITextData_Korean",107,"맡기기"],"store":["UITextData_Korean",108,"찾기"]}
const MODE_CHANGED={"bag":["UITextData_Korean",18511,"맡기기 모드로 변경되었습니다."],"store":["UITextData_Korean",18521,"찾기 모드로 변경되었습니다."]}
const ROOT="UI/Storage/Storage_All.csb"
## The two large pages of the window, decoded beside the first reading of the rows.
const ROOT_PAGES: Array[String]=["UI/UI_Resource/Atlas_Texture2.png","UI/UI_Resource/Atlas_Texture4.png"]
const BAG="UI/Storage/Storage_Inventory.csb"
const STORE="UI/Storage/Storage_AccountInvGridMode.csb"
const SET="UI/FloatingUi/Inventory_Slot_Set.csb"
const SLOT="UI/CommonUi/Common_Slot.csb"
const MEMBER_SCOPES={SLOT:[15728,15316,15012,9004,8328,6880]}
const REQUIRED: Array[String]=[ROOT,BAG,STORE,SET,SLOT]
## Storage_All_Layout in StorageScene (600, 337.5).
const LAYOUT_POSITION=Vector2(600.0,-337.5)
const P_BAG="Inventory/Nd_Inventory/"
const P_STORE="AccountInv_GridMode/Nd_Inventory/"
const SET_SLOTS: Array[String]=["Slot_1","Slot_2","Slot_3","Slot_4"]
## Inventory_Slot_Set's horizontal slot pitch as the line pitch (the main
## inventory, refine and enchant windows' rule).
const ROW_PITCH: float=76.0
const ROW_TAIL: float=40.0
## Lines drawn above and below the view.
const SPARE_LINES: int=1
## Storage_Inventory's SlotSet sits one unit right of the 창고 grid's.
const BAG_ROW_SHIFT=Vector2(1.0,0.0)
const BATCH_BUTTON_SPACING: float=224.0
const OTHER: Array[String]=["Cart","Storage_KeepAuto","Storage_KeepAuto_Equipment","AccountInv_ListMode","Btn_Confirm_On/Fx_Btn_Activation","Btn_Sell_On/Fx_Btn_Activation","Nd_SaleButton","Nd_AutoKeep","Nd_Auto_Set_Group","Btn_Help","Hud_AutoMessage_Dungeon","FullFrameType_A/Fx_Img_BG_Particle","Nd_Spine"]
const BAG_TABS: Array[String]=["all","equip","consume","etc"]
const STORE_TABS: Array[String]=["all","equip","etc"]
const TAB_NODES={"all":"Btn_All","equip":"Btn_Equipment","consume":"Btn_Consume","etc":"Btn_Etc"}
signal closed
var _pack: RefCounted
var _tree: RefCounted
var _hud: WeakRef
var _parent: WeakRef
var _screen: WeakRef
var _scene: Node2D
var _tabs: Dictionary={"bag":"all","store":"all"}
var _scrollers: Dictionary={"bag":Scroller.new(),"store":Scroller.new()}
var _rows: Dictionary={"bag":[],"store":[]}
var _batch_active: bool=false
var _last_out: Dictionary={}
## side -> {line: {scene, out, key}}: the Inventory_Slot_Set lines now drawn.
var _drawn: Dictionary={"bag":{},"store":{}}
## The place of line 0 and the view's height in each list's content.
var _origin: Dictionary={"bag":Vector2.ZERO,"store":Vector2.ZERO}
var _view: Dictionary={"bag":0.0,"store":0.0}
## The line the finger went down on: it is not freed before the finger is up.
var _pressed_line: Dictionary={"bag":-1,"store":-1}
## The press came through the HUD's button router. A window that opens over this
## one (or the app losing focus) takes the finger from the router, and its release
## never comes here.
var _routed_press: bool=false
var _failure_logged: bool=false
var last_result: Dictionary={}
var cart: RefCounted=Cart.new()
var calculator: RefCounted=Calculator.new()
var _cart_ready: bool=false
var _first_opening: bool=true
var _cart_ticket: int=0
## When the cart last moved: the second tap of a double tap finds it empty.
var _cart_moved_at: int=-10000
const DOUBLE_TAP_MSEC: int=1000
## All rows of each side, whatever tab is shown: what the cart may still hold.
var _whole: Dictionary={"bag":[],"store":[]}

## Drag scrolling of one original ScrollView whose first line is extended by
## added lines (the refine / enchant windows' rule).
class Scroller extends RefCounted:
	var content: Node2D
	var top: float=0.0
	var bottom: float=0.0
	var y: Variant=null
	var drag: bool=false
	var moved: float=0.0

	func bind(list_content: Node2D, row_offset: float, lines: int) -> void:
		content=list_content
		if not is_instance_valid(content):return
		top=content.position.y
		resize(row_offset,lines)

	## The end of the list for `lines` lines, drawn or not. A shorter list pulls
	## the content back to its end.
	func resize(row_offset: float, lines: int) -> void:
		bottom=minf(top,-(row_offset+ROW_PITCH*float(lines-1)+ROW_TAIL))
		if y==null:return
		content.position.y=clampf(float(y),bottom,top)

	func keep() -> void:
		if is_instance_valid(content):y=content.position.y

	func input(event: InputEvent) -> void:
		if not is_instance_valid(content):return
		if event is InputEventScreenTouch or (event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT):
			drag=event.pressed
			if event.pressed:moved=0.0
			return
		var delta: float=0.0
		if event is InputEventScreenDrag:delta=event.relative.y
		elif event is InputEventMouseMotion and drag:delta=event.relative.y
		elif event is InputEventMouseButton and event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
			delta=ROW_PITCH*(1.0 if event.button_index==MOUSE_BUTTON_WHEEL_UP else -1.0)
		if delta==0.0:return
		var scale_y: float=absf(content.get_global_transform_with_canvas().get_scale().y)
		if scale_y>0.0 and not event is InputEventMouseButton:delta/=scale_y
		moved+=absf(delta)
		content.position.y=clampf(content.position.y+delta,bottom,top)
		y=content.position.y

func configure(pack: RefCounted, hud: Node) -> Dictionary:
	for member: String in REQUIRED:
		if not pack.manifest.get("scenes",{}).has(member):return {"ok":false,"handled":false,"code":"source_storage_window_member_missing","member":member}
	_pack=pack
	_tree=NamedTree.new(pack,MEMBER_SCOPES)
	_hud=weakref(hud)
	calculator.configure(pack)
	return {"ok":true,"configured":true}

func is_open() -> bool:
	return is_instance_valid(_scene) and not _scene.is_queued_for_deletion()

## `screen` is the existing warehouse screen (renewal_warehouse) that owns the
## rows and the transfer confirmation.
func open(parent: Node, screen: Object) -> Dictionary:
	if not is_instance_valid(parent) or not is_instance_valid(screen):return _fail("source_storage_window_host_unavailable")
	_parent=weakref(parent)
	_screen=weakref(screen)
	_tabs={"bag":"all","store":"all"}
	cart.reset()
	_cart_ready=cart.available(_pack)
	for scroller: Scroller in _scrollers.values():scroller.y=null
	_pressed_line={"bag":-1,"store":-1}
	_failure_logged=false
	return _stage()

func refresh() -> Dictionary:
	if not is_open() or _batch_active:return {"ok":true,"handled":false}
	var result: Dictionary=_update(["bag","store"])
	if _cart_ready:cart.redraw()
	return result

## The bag changed outside this window (`seen`: renewal_hud._bag_seen): only the
## rows of the names that differ from the last reading are read again, and the
## list keeps its place. False while a finger is on the list, so a tap never
## meets another row than the one it was put on.
func follow_bag(seen: Dictionary) -> bool:
	if not is_open() or seen==_seen_bag:return true
	if _batch_active or int(_pressed_line.bag)>=0:return false
	for name: Variant in seen:
		if seen[name]!=_seen_bag.get(name):_changed_names[name]=true
	for name: Variant in _seen_bag:
		if not seen.has(name):_changed_names[name]=true
	var listed: Array=cart.state()
	_update(["bag"])
	_changed_names={}
	if _cart_ready:
		if cart.state()==listed:cart.redraw_weight()
		else:cart.redraw()
	return true

## The router holds no finger any more: the line it pressed is not held either.
func drop_lost_press() -> void:
	if not _routed_press:return
	_routed_press=false
	_pressed_line={"bag":-1,"store":-1}

## The bag as the rows were last read from it.
var _seen_bag: Dictionary={}
var _changed_names: Dictionary={}

## `fresh` in the place of the rows of the changed names; rows are in name order.
func _with_changed(rows_in: Array, fresh: Array) -> Array:
	var kept: Array=rows_in.filter(func(row: Dictionary) -> bool:return not _changed_names.has(row.name))
	var out: Array=[]
	var at: int=0
	for row: Dictionary in kept:
		while at<fresh.size() and str(fresh[at].name)<str(row.name):
			out.append(fresh[at])
			at+=1
		out.append(row)
	return out+fresh.slice(at)

func close() -> void:
	calculator.close()
	cart.reset()
	_cart_ticket+=1
	_whole={"bag":[],"store":[]}
	var previous: Node2D=_scene
	_scene=null
	for scroller: Scroller in _scrollers.values():scroller.content=null
	_pressed_line={"bag":-1,"store":-1}
	_drawn={"bag":{},"store":{}}
	_last_out={}
	_rows={"bag":[],"store":[]}
	if is_instance_valid(previous) and not previous.is_queued_for_deletion():
		previous.hide()
		previous.queue_free()

func node_keys() -> Dictionary:
	return _last_out

func rows(side: String) -> Array:
	return _rows.get(side,[])

func tab(side: String) -> String:
	return str(_tabs.get(side,"all"))

## --- Model ------------------------------------------------------------------

## The warehouse screen's rows of one side filtered by its tab.
static func filter(rows_in: Array, tab_name: String, classify: Callable) -> Array:
	if tab_name=="all":return rows_in.duplicate()
	var out: Array=[]
	for row: Variant in rows_in:
		if row is Dictionary and str(classify.call(row))==tab_name:out.append(row)
	return out

## 장비 / 소모 / 기타 by the item's catalog record (the bag's own split).
static func kind_of(record: Dictionary, equipment: bool) -> String:
	if equipment:return "equip"
	if str(record.get("slot","")).to_lower()=="consumable" or str(record.get("type",""))=="소모품":return "consume"
	return "etc"

static func reference_of(row: Dictionary) -> String:
	var id: String=str(row.get("instance_id",""))
	return str(row.get("name",""))+("@@@"+id if not id.is_empty() else "")

static func amount_text(row: Dictionary) -> String:
	if not (row.get("native_stack",false) or row.get("quest_stack",false)) and not str(row.get("instance_id","")).is_empty():
		var level: int=int(row.get("level",0))
		return "+%d" % level if level>0 else ""
	var count: int=int(row.get("count",0))
	return str(count) if count>1 else ""

func _side_rows(side: String) -> Array:
	var screen: Object=_screen.get_ref() if _screen!=null else null
	if screen==null:return []
	var partly: bool=side=="bag" and not _changed_names.is_empty()
	var hud: Object=_hud.get_ref() if _hud!=null else null
	if side=="bag" and hud!=null and hud.has_method("_bag_seen"):_seen_bag=hud.call("_bag_seen")
	var all_rows: Array=screen.call("rows_of",side=="bag",_changed_names) if partly else screen.call("rows_for",side=="bag")
	_whole[side]=_with_changed(_whole[side],all_rows) if partly else all_rows
	var store_tab: String=str(_tabs[side])
	# 창고 has no 소모 tab: its 기타 holds consumables too.
	var classify: Callable=func(row: Dictionary) -> String:
		var kind: String=str(row.get("tab_hint",""))
		if kind.is_empty():kind=kind_of(_record(row,side),bool(screen.call("_is_equipment",str(row.get("name","")))))
		return "etc" if side=="store" and kind=="consume" else kind
	var listed: Array=filter(all_rows,store_tab,classify)
	return _with_changed(_rows[side],listed) if partly else listed

func _record(row: Dictionary, side: String) -> Dictionary:
	var screen: Object=_screen.get_ref() if _screen!=null else null
	if screen==null:return {}
	var world: Object=screen.get("world")
	var name: String=str(row.get("name",""))
	var record: Dictionary=world.call("_find_catalog_item_record",name)
	# A blessed/cursed stack is not a catalog row; its picture is its base row's.
	if record.is_empty():record=preload("res://scripts/loot/patch523_monster_drops.gd").bless_stack_record(name,func(base: String) -> Dictionary: return world.call("_find_catalog_item_record",base))
	var id: String=str(row.get("instance_id",""))
	var physical: Variant=world.get("item_instances") if side=="bag" else world.get("warehouse").get("instances")
	if not id.is_empty() and physical is Dictionary and physical.has(id) and physical[id] is Dictionary:record=physical[id].get("record",record)
	return record

## Used / all slots of the whole bag, whatever tab is shown (authored
## "120/120"), with the bag window's own capacity. The warehouse has no slot
## limit here, so its side keeps the bare count.
static func slot_text(world: Object, hud: Object, shown: int) -> String:
	var bag: Variant=hud.get("lineage_inventory_ui") if hud!=null else null
	var service: Variant=world.get("inventory_automation") if world!=null else null
	if bag==null or service==null:return str(shown)
	return "%d/%d" % [service.maintenance.schedule_occupied_slots(),bag._slot_capacity()]

func _count_text(side: String) -> String:
	var count: int=(_rows[side] as Array).size()
	return slot_text(_screen.get_ref().get("world"),_hud.get_ref(),count) if side=="bag" else str(count)

## --- Stage ------------------------------------------------------------------

func _load_rows() -> void:
	_rows={"bag":_side_rows("bag"),"store":_side_rows("store")}

func _stage() -> Dictionary:
	var parent: Object=_parent.get_ref() if _parent!=null else null
	var hud: Node=_hud.get_ref() if _hud!=null else null
	if parent==null or hud==null or _screen==null or _screen.get_ref()==null:return _fail("source_storage_window_host_unavailable")
	if _first_opening and _pack.has_method("with_required_pages"):_pack.with_required_pages(ROOT_PAGES,_load_rows)
	else:_load_rows()
	_first_opening=false
	var spec: Dictionary={}
	for name: String in OTHER:spec[name]={"exclude":true}
	# The background under Img_bg_Event, authored hidden and never shown.
	spec["FullFrameType_A/Img_bg1"]={"exclude":true}
	spec["Nd_TopMenu/Btn_Close"]={"activate":Callable(self,"_close_requested")}
	spec["Btn_Sell_On"]={"visible":true,"activate":Callable(self,"_batch_requested").bind("bag")}
	spec["Btn_Confirm_On"]={"visible":true,"activate":Callable(self,"_batch_requested").bind("store")}
	if _cart_ready:
		spec["Btn_Sell_On"]={"visible":cart.side=="bag","activate":Callable(self,"_cart_move")}
		spec["Btn_Confirm_On"]={"visible":cart.side=="store","activate":Callable(self,"_cart_move")}
		spec["Nd_TopMenu/Label_Title"]={"role":"source_text","text":TEXTS.original(MODE_NAME[cart.side])}
	for side: String in ["bag","store"]:
		var p: String=P_BAG if side=="bag" else P_STORE
		var tabs: Array[String]=BAG_TABS if side=="bag" else STORE_TABS
		for tab_name: String in tabs:
			var on: bool=_tabs[side]==tab_name
			spec[p+"Tab/"+TAB_NODES[tab_name]+"_On"]={"visible":on}
			spec[p+"Tab/"+TAB_NODES[tab_name]+"_Off"]={"visible":not on,"activate":Callable(self,"_set_tab").bind(side,tab_name)}
		spec[p+"Nd_Number/Label_Count"]={"role":"source_text","text":_count_text(side)}
		spec[p+"ScrollView"]={"role":"source_scroll","input":Callable(self,"_list_input").bind(side)}
	# The 창고 grid's own first line only gives the place: every line, the first
	# too, is drawn below from the same rows.
	for name: String in ["Nd_Slot/Fx_Slot_UnLock","Nd_Slot_Extension","Nd_Slot_Extension_Lock"]:spec[P_STORE+"ScrollView/SlotSet/"+name]={"exclude":true}
	for slot: String in SET_SLOTS:spec[P_STORE+"ScrollView/SlotSet/Nd_Slot/"+slot]={"exclude":true}
	var out: Dictionary={}
	var built: Dictionary=_tree.scene_of(ROOT,spec,out)
	if not built.get("ok",false):
		last_result=built
		return built
	var next: Node2D=built.scene
	# Both authored actions share a position. Put each below its own side.
	var deposit: Node2D=_node(next,out,"Btn_Sell_On")
	var withdraw: Node2D=_node(next,out,"Btn_Confirm_On")
	if not _cart_ready and is_instance_valid(deposit) and is_instance_valid(withdraw):
		deposit.position.x+=BATCH_BUTTON_SPACING*0.5
		withdraw.position.x-=BATCH_BUTTON_SPACING*0.5
	var first: Variant=_node(next,out,P_STORE+"ScrollView/SlotSet")
	var store_content: Variant=_content(first)
	var bag_content: Variant=_scroll_content(next,out,P_BAG+"ScrollView")
	if not first is Node2D or not store_content is Node2D or not bag_content is Node2D:
		next.free()
		last_result=_fail("source_storage_window_slot_rows_missing")
		return last_result
	var row_position: Vector2=_offset_in(first,store_content)
	_origin={"bag":row_position+BAG_ROW_SHIFT,"store":row_position}
	var previous: Node2D=_scene
	next.position=LAYOUT_POSITION
	parent.add_child(next)
	next.z_index=150
	_scene=next
	_last_out=out
	_drawn={"bag":{},"store":{}}
	if _cart_ready:
		var mounted: Dictionary=cart.mount(next,self)
		if not mounted.get("ok",false):
			# The window without its cart: one item at a time, as before.
			_cart_ready=false
			cart.reset()
			last_result["cart"]=mounted
			return _stage()
	for side: String in ["bag","store"]:
		_input_below_content(next,out,(P_BAG if side=="bag" else P_STORE)+"ScrollView")
		var content: Variant=bag_content if side=="bag" else store_content
		_view[side]=float(_node(next,out,(P_BAG if side=="bag" else P_STORE)+"ScrollView").get_meta("source_size")[1])
		(_scrollers[side] as Scroller).bind(content,_origin.store.y,_lines(side))
	if is_instance_valid(previous) and not previous.is_queued_for_deletion():
		previous.hide()
		previous.queue_free()
	for side: String in ["bag","store"]:
		var drawn: Dictionary=_ensure_lines(side)
		if not drawn.get("ok",false):
			close()
			last_result=drawn
			return drawn
	return _report()

func _report() -> Dictionary:
	var pictures: int=0
	for side: String in ["bag","store"]:
		for line: int in _drawn[side]:pictures+=int(_drawn[side][line].pictures)
	last_result={"ok":true,"handled":true,"member":ROOT,"bag_rows":_rows.bag.size(),"store_rows":_rows.store.size(),"pictures":pictures,"bag_tab":_tabs.bag,"store_tab":_tabs.store}
	return last_result

## New rows for `sides` in the open window: the lines in view that show
## something else now, the count and the tab marks. The list keeps its place.
## If a line cannot be built, that side stays whole as it was, rows, tab and
## all: what a player sees and taps still belongs together, and the world asks
## its own state again at every move.
func _update(sides: Array) -> Dictionary:
	for side: String in sides:
		var p: String=P_BAG if side=="bag" else P_STORE
		var scroller: Scroller=_scrollers[side]
		if not is_instance_valid(scroller.content):return _fail("source_storage_window_slot_rows_missing")
		var before: Array=_rows[side]
		_rows[side]=_side_rows(side)
		# The whole side: a listed item of another tab stays listed.
		if _cart_ready and cart.side==side:cart.prune(_whole[side])
		scroller.keep()
		scroller.resize(_origin.store.y,_lines(side))
		var drawn: Dictionary=_ensure_lines(side,true)
		if not drawn.get("ok",false):
			_rows[side]=before
			scroller.resize(_origin.store.y,_lines(side))
			return drawn
		_set_node_text(p+"Nd_Number/Label_Count",_count_text(side))
		for tab_name: String in (BAG_TABS if side=="bag" else STORE_TABS):
			_set_node_visible(p+"Tab/"+TAB_NODES[tab_name]+"_On",_tabs[side]==tab_name)
			_set_node_visible(p+"Tab/"+TAB_NODES[tab_name]+"_Off",_tabs[side]!=tab_name)
	return _report()

func _set_node_text(suffix: String, text: String) -> void:
	var located: Dictionary=NamedTree.locate(_scene,_last_out,suffix)
	if located.get("ok",false):located.player.set_bound_text(located.offset,text)

func _set_node_visible(suffix: String, shown: bool) -> void:
	var located: Dictionary=NamedTree.locate(_scene,_last_out,suffix)
	if located.get("ok",false):located.player.set_bound_visible(located.offset,shown)

func _lines(side: String) -> int:
	return maxi(1,ceili(float((_rows[side] as Array).size())/float(SET_SLOTS.size())))

func _routed_input(event: InputEvent, input: Callable) -> void:
	input.call(event)
	if event is InputEventScreenTouch:_routed_press=event.pressed and not event.canceled

## A drag or wheel, then the lines it reveals: before anything is drawn.
func _list_input(event: InputEvent, side: String) -> void:
	var scroller: Scroller=_scrollers[side]
	if event is InputEventScreenTouch or event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT:
		_pressed_line[side]=-1
		_routed_press=false
		if event.pressed and is_instance_valid(scroller.content):
			var at: float=(scroller.content.get_global_transform_with_canvas().affine_inverse()*event.position).y
			_pressed_line[side]=roundi((at-float(_origin[side].y))/ROW_PITCH)
	scroller.input(event)
	_ensure_lines(side)

## [first, end) of the lines in view. The content's origin is the list's lower
## edge; line 0 stands at _origin.
func _shown_lines(side: String) -> Vector2i:
	var content: Node2D=(_scrollers[side] as Scroller).content
	var first_at: float=content.position.y+float(_origin[side].y)
	var first: int=floori((-float(_view[side])-ROW_PITCH*0.5-first_at)/ROW_PITCH)-SPARE_LINES
	var end: int=ceili((ROW_PITCH*0.5-first_at)/ROW_PITCH)+SPARE_LINES
	return Vector2i(clampi(first,0,_lines(side)),clampi(end,0,_lines(side)))

## Draws the lines in view and frees the others. `compare`: the rows may have
## changed, so a drawn line that shows something else is drawn again. A line
## under the finger stays until the finger is up.
## New lines are built before the old ones go. If one cannot be built, a scroll
## leaves that place empty and tries again with its next event; with `compare`
## every old line stays as it was.
func _ensure_lines(side: String, compare: bool=false) -> Dictionary:
	var scroller: Scroller=_scrollers[side]
	if not is_instance_valid(scroller.content):return {"ok":true}
	var shown: Vector2i=_shown_lines(side)
	var drawn: Dictionary=_drawn[side]
	var wanted: Array=range(shown.x,shown.y)
	var held: int=_pressed_line[side]
	if drawn.has(held) and not wanted.has(held) and held<_lines(side):wanted.append(held)
	var fresh: Dictionary={}
	var failed: Dictionary={"ok":true}
	for line: int in wanted:
		if drawn.has(line) and not compare:continue
		var data: Array=_line_data(side,line)
		var key: int=hash(data)
		if drawn.has(line) and int(drawn[line].key)==key:continue
		var built: Dictionary=_draw_line(side,line,data)
		if built.get("ok",false):
			built.key=key
			fresh[line]=built
			continue
		failed=built
		if compare:
			for made: Dictionary in fresh.values():_free_line(made)
			return _line_failed(side,line,failed)
	for line: int in drawn.keys():
		if fresh.has(line) or not wanted.has(line):
			_free_line(drawn[line])
			drawn.erase(line)
	drawn.merge(fresh)
	return failed if failed.ok else _line_failed(side,-1,failed)

## Kept in last_result, and once per opening in the log.
func _line_failed(side: String, line: int, problem: Dictionary) -> Dictionary:
	last_result=problem.merged({"ok":false,"side":side,"line":line},true)
	if not _failure_logged:
		_failure_logged=true
		print("WAREHOUSE_LINE_NOT_DRAWN ",JSON.stringify(last_result))
	return last_result

## Everything line `line` is drawn from: each slot's row, its record and
## whether it is in the cart.
func _line_data(side: String, line: int) -> Array:
	var listing: Array=_rows[side]
	var data: Array=[]
	for index: int in SET_SLOTS.size():
		var at: int=line*SET_SLOTS.size()+index
		data.append([listing[at],_record(listing[at],side),_in_cart(side,listing[at])] if at<listing.size() else [])
	return data

func _draw_line(side: String, line: int, data: Array) -> Dictionary:
	var row_out: Dictionary={}
	var spec: Dictionary={}
	for name: String in ["Nd_Slot/Fx_Slot_UnLock","Nd_Slot_Extension","Nd_Slot_Extension_Lock"]:spec[name]={"exclude":true}
	for index: int in SET_SLOTS.size():
		var key: String="Nd_Slot/"+SET_SLOTS[index]+"/"
		var row: Dictionary=data[index][0] if not data[index].is_empty() else {}
		spec[key+"Sp_IconSample"]={"role":"source_asset_slot","visible":false}
		# The slot's own ring: the item is in the cart.
		spec[key+"Sp_Select"]={"visible":not data[index].is_empty() and data[index][2]}
		# Icn_Slot_Equip.png, the bag's own worn mark (source_main_inventory_markers).
		spec[key+"Sp_Left_Top"]={"visible":bool(row.get("worn",false))}
		var text: String=amount_text(row) if not row.is_empty() else ""
		spec[key+"Text_Amount"]={"role":"source_text","text":text,"visible":not text.is_empty()}
		spec[key+"Btn"]={"activate":Callable(self,"_slot_pressed").bind(side,line*SET_SLOTS.size()+index)}
	var built: Dictionary=_tree.scene_of(SET,spec,row_out)
	if not built.get("ok",false):return built
	var scene: Node2D=built.scene
	scene.position=_origin[side]+Vector2(0.0,ROW_PITCH*float(line))
	(_scrollers[side] as Scroller).content.add_child(scene)
	var pictures: int=0
	for index: int in SET_SLOTS.size():
		var key: String="Nd_Slot/"+SET_SLOTS[index]+"/"
		_forward(scene,row_out,key+"Btn",Callable(self,"_list_input").bind(side))
		if not data[index].is_empty() and _picture(scene,row_out,key+"Sp_IconSample",data[index][1],str(data[index][0].get("name",""))):pictures+=1
	return {"ok":true,"scene":scene,"out":row_out,"pictures":pictures}

## Out of the window at once, freed after the event that caused it.
static func _free_line(entry: Dictionary) -> void:
	if not is_instance_valid(entry.scene):return
	entry.scene.hide()
	entry.scene.queue_free()

func _node(root: Node2D, out: Dictionary, suffix: String) -> Variant:
	var located: Dictionary=NamedTree.locate(root,out,suffix)
	if not located.get("ok",false):return null
	return located.player.source_nodes.get(located.offset)

## The ScrollView's moving content (SourceOriginalScrollContent).
static func _content(row: Variant) -> Variant:
	if not row is Node:return null
	var node: Node=(row as Node).get_parent()
	while node!=null and node.name!="SourceOriginalScrollContent":node=node.get_parent()
	return node

func _scroll_content(root: Node2D, out: Dictionary, suffix: String) -> Variant:
	var node: Variant=_node(root,out,suffix)
	return (node as Node).find_child("SourceOriginalScrollContent",true,false) if node is Node else null

## `row`'s position in `content`'s space.
static func _offset_in(row: Node2D, content: Node2D) -> Vector2:
	var offset: Vector2=row.position
	var node: Node=row.get_parent()
	while node!=null and node!=content:
		if node is Node2D:offset+=(node as Node2D).position
		node=node.get_parent()
	return offset

## The ScrollView's drag area is created above its content; under the content
## the slot buttons receive their taps (drags over them are forwarded back).
static func _input_below_content(root: Node2D, out: Dictionary, suffix: String) -> void:
	var located: Dictionary=NamedTree.locate(root,out,suffix)
	if not located.get("ok",false):return
	var node: Variant=located.player.source_nodes.get(located.offset)
	var scroll: Variant=node.get_meta("source_scroll") if is_instance_valid(node) and node.has_meta("source_scroll") else null
	var area: Variant=scroll.input_control() if is_instance_valid(scroll) else null
	if area is Control and area.get_parent()==scroll:scroll.move_child(area,0)

func _forward(root: Node2D, out: Dictionary, suffix: String, input: Callable) -> void:
	var node: Variant=_node(root,out,suffix)
	var button: Variant=node.get_meta("source_button",null) if is_instance_valid(node) and node.has_meta("source_button") else null
	var area: Variant=button.get("_input_area") if is_instance_valid(button) else null
	if area is Control:
		# The native router consumes screen touches before GUI input. Forward
		# that same gesture so a drag scrolls and the next tap starts cleanly.
		button.set_meta("source_drag_forward",Callable(self,"_routed_input").bind(input))
		preload("res://scripts/ui/original_ui/source_button_router.gd").connect_list_input(area,input)

## The item picture the existing image owner resolves; none -> the slot stays empty.
func _picture(root: Node2D, out: Dictionary, suffix: String, record: Dictionary, title: String) -> bool:
	if record.is_empty():return false
	var located: Dictionary=NamedTree.locate(root,out,suffix)
	if not located.get("ok",false):return false
	var info: Dictionary=SourceImages.describe_item(record,title)
	return NativeIcons.show_item(located.player,located.offset,info,_hud.get_ref())

## --- Actions -----------------------------------------------------------------

## 소지품 item -> 보관, 창고 item -> 찾기 (the warehouse screen's confirmation).
func _slot_pressed(side: String, index: int) -> Dictionary:
	if (_scrollers[side] as Scroller).moved>12.0:return {"ok":true,"ignored_after_drag":true}
	var listing: Array=_rows.get(side,[])
	if index<0 or index>=listing.size():return {"ok":true,"empty_slot":true}
	var screen: Object=_screen.get_ref() if _screen!=null else null
	if screen==null:return _fail("source_storage_window_host_unavailable")
	if _cart_ready:return _cart_requested(side,listing[index],screen)
	var reference: String=reference_of(listing[index])
	screen.call("request_drop" if side=="bag" else "request_withdraw",reference)
	return {"ok":true,"requested":"deposit" if side=="bag" else "withdraw","reference":reference}

## A tapped item goes into the cart: a single one at once (a second tap takes it
## out), a stack after its count. The world's own refusal comes first.
func _cart_requested(side: String, row: Dictionary, screen: Object) -> Dictionary:
	if calculator.is_open():return {"ok":true,"ignored_under_keypad":true}
	var hud: Node=_hud.get_ref()
	var world: Node=hud.get_parent()
	var name: String=str(row.name)
	var id: String=str(row.get("instance_id",""))
	if side=="bag" and screen.call("_refuse_worn",id):return {"ok":true,"refused":"worn"}
	var refusal: String=world.call("_warehouse_refusal",name,"deposit" if side=="bag" else "withdraw",id)
	var limit: int=int(row.get("count",1))
	if refusal.is_empty() and name.begins_with(HELD_TRADE.PREFIX):
		var held: Dictionary=HELD_TRADE.quote(world,name,id,1,true)
		if side!="bag" or not held.get("ok",false):refusal=str(held.get("reason",HELD_TRADE.NO_TRADE))
	if not refusal.is_empty():
		hud.call("show_message",refusal)
		return {"ok":true,"refused":refusal}
	if limit<=1:
		var listed: int=cart.index_of(name,id) if cart.side==side else -1
		if listed>=0:return _cart_removed(name,id)
		_cart_staged(1,side,row,1,_cart_ticket)
		return {"ok":true,"listed":name}
	return _cart_keypad(side,row,limit)

func _cart_keypad(side: String, row: Dictionary, limit: int) -> Dictionary:
	_cart_ticket+=1
	var opened: Dictionary=calculator.open(_parent.get_ref(),limit,Callable(self,"_cart_staged").bind(side,row,limit,_cart_ticket))
	if opened.get("handled",false):return {"ok":true,"calculator":true,"maximum":limit}
	_hud.get_ref().call("_report_original_window_unavailable","창고 수량 입력",opened)
	return opened

func _cart_staged(amount: int, side: String, row: Dictionary, limit: int, ticket: int) -> void:
	if not is_open() or ticket!=_cart_ticket:return
	var turned: bool=cart.side!=side
	cart.stage(side,row,limit,amount)
	if turned:
		_hud.get_ref().call("show_message",TEXTS.original(MODE_CHANGED[side]))
		var title: Dictionary=NamedTree.locate(_scene,_last_out,"Nd_TopMenu/Label_Title")
		title.player.set_bound_text(title.offset,TEXTS.original(MODE_NAME[side]))
		for entry: Array in [["Btn_Sell_On","bag"],["Btn_Confirm_On","store"]]:
			var button: Dictionary=NamedTree.locate(_scene,_last_out,entry[0])
			button.player.set_bound_visible(button.offset,side==entry[1])
	_cart_changed()

func _cart_changed() -> void:
	cart.redraw()
	for side: String in ["bag","store"]:_ensure_lines(side,true)

func _cart_removed(name: String, id: String) -> Dictionary:
	if calculator.is_open() or cart.dragged():return {"ok":true,"ignored":true}
	var index: int=cart.index_of(name,id)
	if index<0:return {"ok":true,"ignored":true}
	cart.remove(index)
	_cart_ticket+=1
	_cart_changed()
	return {"ok":true,"unlisted":name}

func _cart_add(count: int) -> Dictionary:
	if calculator.is_open() or _nothing_chosen():return {"ok":true,"ignored":true}
	if not cart.add(count):_hud.get_ref().call("show_message","가진 %s개를 모두 담았습니다" % AMOUNT.full(int(cart.lines[cart.index_of(cart.chosen[0],cart.chosen[1])].limit)))
	_cart_changed()
	return {"ok":true}

func _cart_direct() -> Dictionary:
	if calculator.is_open() or _nothing_chosen():return {"ok":true,"ignored":true}
	var line: Dictionary=cart.lines[cart.index_of(cart.chosen[0],cart.chosen[1])]
	return _cart_keypad(cart.side,line.row,int(line.limit))

func _nothing_chosen() -> bool:
	if not cart.lines.is_empty():return false
	_hud.get_ref().call("show_message","먼저 소지품이나 창고에서 아이템을 선택하세요")
	return true

## 모두 맡기기 / 모두 찾기: what the cart holds. The cart itself is the check, as
## the original help says, and the way back is open: no further question. The
## whole cart is asked again first; one refused item and nothing moves. Whole
## rows share one save; a part of a physical stack is its own save, because the
## stack owner's save rule knows one divided stack at a time. A save that fails
## ends it: what has not moved stays in the cart.
func _cart_move() -> Dictionary:
	if calculator.is_open() or _batch_active:return {"ok":true,"ignored":true}
	var hud: Node=_hud.get_ref()
	var world: Node=hud.get_parent()
	var storing: bool=cart.side=="bag"
	# AUTO may have used from a staged stack: the cart holds what is left of it.
	if not cart.lines.is_empty():refresh()
	if cart.lines.is_empty():
		if Time.get_ticks_msec()-_cart_moved_at<DOUBLE_TAP_MSEC:return {"ok":true,"ignored":true}
		hud.show_message("담은 아이템이 없습니다. 탭 전체를 맡기려면 일괄 보관을 누르세요" if storing else "담은 아이템이 없습니다. 탭 전체를 찾으려면 일괄 찾기를 누르세요")
		return {"ok":true,"empty":true}
	_cart_ticket+=1
	var listing: Array=cart.batch()
	var refused: Dictionary=BATCH.refusal(world,listing,"deposit" if storing else "withdraw")
	if not refused.is_empty():
		hud.show_message("%s · %s · 아무것도 옮기지 않았습니다" % [_shown_name(refused.row),refused.reason])
		return {"ok":true,"refused":refused.reason}
	var result: Dictionary=move_all(cart.side,listing)
	var moved: int=int(result.batch.next)
	var kept: Array=listing.slice(moved)
	var left: Dictionary={}
	for index: int in kept.size():left[[str(kept[index].name),str(kept[index].get("instance_id",""))]]=int(result.batch.left) if index==0 and int(result.batch.left)>0 else int(kept[index].count)
	for index: int in range(cart.lines.size()-1,-1,-1):
		var line: Dictionary=cart.lines[index]
		if left.has([line.name,line.id]):line.quantity=mini(int(line.limit),left[[line.name,line.id]])
		else:cart.lines.remove_at(index)
	_cart_changed()
	var act: String="맡기기" if storing else "찾기"
	var text: String="창고 %s 완료 · " % act+("%s ×%s" % [_shown_name(listing[0]),AMOUNT.full(int(listing[0].count))] if listing.size()==1 else "%d개 항목" % moved)
	if not kept.is_empty():
		var why: String=str(hud.message_label.text)
		text="창고 %s · %d개 항목 완료 · 옮기지 못함: %s%s · %s" % [act,moved,", ".join(kept.slice(0,2).map(_shown_name))," 외 %d개" % (kept.size()-2) if kept.size()>2 else "",why]
		hud.append_log(text)
	hud.show_message(text)
	_cart_moved_at=Time.get_ticks_msec()
	return result

func _shown_name(row: Dictionary) -> String:
	var level: int=int(row.get("level",0))
	return ("+%d " % level if level>0 else "")+IDENTITY.display_name(_record(row,cart.side),str(row.name))

func _in_cart(side: String, row: Dictionary) -> bool:
	return _cart_ready and cart.side==side and cart.index_of(str(row.name),str(row.get("instance_id","")))>=0

func cart_text(line: Dictionary) -> String:
	if int(line.limit)<=1:return amount_text(line.row)
	return AMOUNT.full(int(line.quantity))

func cart_picture(root: Node2D, out: Dictionary, prefix: String, line: Dictionary, drag: Callable) -> bool:
	var drawn: bool=_picture(root,out,prefix+"Sp_IconSample",_record(line.row,cart.side),line.name)
	var node: Variant=_node(root,out,prefix+"Btn")
	var button: Variant=node.get_meta("source_button") if is_instance_valid(node) and node.has_meta("source_button") else null
	var area: Variant=button.get("_input_area") if is_instance_valid(button) else null
	if area is Control:
		button.set_meta("source_drag_forward",drag)
		preload("res://scripts/ui/original_ui/source_button_router.gd").connect_list_input(area,drag)
	return drawn

## Millionths of a weight point, as Order.held_weight counts.
func cart_weight(lines: Array) -> int:
	var world: Object=_hud.get_ref().get_parent()
	var units: int=0
	for line: Dictionary in lines:units+=int(line.quantity)*int(world.carried_weight.unit(line.name,world.item_weight_index))
	return roundi(float(units)/float(world.carried_weight.scale)*1000000.0)

func _set_tab(side: String, tab_name: String) -> Dictionary:
	if calculator.is_open():return {"ok":true,"ignored_under_keypad":true}
	var before: String=_tabs[side]
	_tabs[side]=tab_name
	# A finger still down on this side belongs to the list before.
	_pressed_line[side]=-1
	var scroller: Scroller=_scrollers[side]
	# The other list keeps its place; this one starts at its top.
	var place: float=scroller.content.position.y if is_instance_valid(scroller.content) else 0.0
	if is_instance_valid(scroller.content):scroller.content.position.y=scroller.top
	var result: Dictionary=_update([side])
	if not result.get("ok",false):
		_tabs[side]=before
		if is_instance_valid(scroller.content):scroller.content.position.y=place
	return result

## ConstantData #54841 AccountStorageMaxCount. The warehouse guide's
## 일괄 찾기 selects the top 40 rows, not 40 units. Capture that same
## selection for both the review and the callback, before cloning rows.
const WITHDRAW_ROWS: int=40
func _batch_requested(side: String) -> Dictionary:
	if calculator.is_open():return {"ok":true,"ignored_under_keypad":true}
	var rows_in_tab: Array=_rows.get(side,[])
	# Worn gear is shown but stays on the character.
	var listing: Array=rows_in_tab.slice(0,WITHDRAW_ROWS,1,true) if side=="store" else rows_in_tab.filter(func(row: Dictionary) -> bool:return not row.get("worn",false) or str(row.get("instance_id","")).is_empty()).duplicate(true)
	var hud: Node=_hud.get_ref() if _hud!=null else null
	if hud==null:return _fail("source_storage_window_host_unavailable")
	if listing.is_empty():
		if hud.has_method("show_message"):hud.call("show_message","옮길 아이템이 없습니다")
		return {"ok":true,"empty":true}
	# UITextData_Korean 54901 / 54921 beside the cart.
	var title: String=("일괄 보관" if side=="bag" else "일괄 찾기") if _cart_ready else "모두 맡기기" if side=="bag" else "모두 찾기"
	var dialog: Control=hud.confirm_source_action(title,"%d개 항목을 %s" % [listing.size(),"창고에 맡깁니다" if side=="bag" else "창고에서 찾습니다"],title,func(_amount: int) -> void: move_all(side,listing),true)
	if dialog==null:return _fail("source_storage_batch_review_unavailable")
	return {"ok":true,"asked":title,"rows":listing.size()}

## Moves `listing` through one shared save (warehouse_batch.gd); stops at the
## first row the world refuses.
func move_all(side: String, listing: Array) -> Dictionary:
	var hud: Node=_hud.get_ref() if _hud!=null else null
	var world: Node=hud.get_parent() if hud!=null else null
	if world==null:return _fail("source_storage_window_host_unavailable")
	var direction: String="deposit" if side=="bag" else "withdraw"
	var moved: int=0
	var stopped: String=""
	_batch_active=true
	var index: int=0
	var remaining: int=0
	while index<listing.size():
		# Every row that can travel together goes in one save; the row it stops
		# at without a refusal (quest-held, awakening) uses its own transfer.
		var bulk: Dictionary=BATCH.move(world,listing,index,direction)
		moved+=int(bulk.moved)
		index=int(bulk.next)
		stopped=str(bulk.stopped_at)
		if not stopped.is_empty() or index>=listing.size():break
		var row: Dictionary=listing[index]
		var item: String=str(row.get("name",""))
		var id: String=str(row.get("instance_id",""))
		var held_ids: Array=row.get("ids",[]) if row.get("quest_stack",false) else []
		var held_index: int=0
		var left: int=int(row.get("count",1))
		while left>0 and stopped.is_empty():
			if not held_ids.is_empty():
				while held_index<held_ids.size() and not world.item_instances.has(held_ids[held_index]):held_index+=1
				if held_index>=held_ids.size():stopped=item;break
				id=str(held_ids[held_index])
			var amount: int=left if held_ids.is_empty() else mini(left,int(HELD_TRADE.quote(world,item,id,1,side=="bag").get("maximum",left)))
			var balance_id: String=id if held_ids.is_empty() else ""
			var before: int=_held(world,side,item,balance_id)
			hud.emit_signal("warehouse_transfer_requested",item,amount,direction,id)
			var after: int=_held(world,side,item,balance_id)
			if after>=before:
				stopped=item
				break
			left-=before-after
			moved+=1
		if not stopped.is_empty():
			remaining=left
			break
		index+=1
	_batch_active=false
	var result: Dictionary=refresh()
	result["batch"]={"moved":moved,"stopped_at":stopped,"next":index,"left":remaining}
	return result

## A selected physical stack may still exist after a successful partial move.
static func _held(world: Node, side: String, item: String, id: String) -> int:
	if not id.is_empty():
		var instances: Dictionary=world.item_instances if side=="bag" else world.warehouse.instances
		var entry: Dictionary=instances.get(id,{})
		return int(entry.get(STACK.QUANTITY,1)) if entry.get("name")==item else 0
	var amounts: Dictionary=world.inventory if side=="bag" else world.warehouse.stacks
	return int(amounts.get(item,0))

func _close_requested() -> Dictionary:
	if calculator.is_open():return {"ok":true,"ignored_under_keypad":true}
	close()
	closed.emit()
	return {"ok":true,"closed":true}

static func _fail(code: String) -> Dictionary:
	return {"ok":false,"handled":false,"code":code}
