extends RefCounted
## The warehouse's authored cart (Storage_All: Cart, Nd_SaleButton 1 / 10 / 100
## / 직접 입력). The original help reads "카트에서 보관 내역을 확인해주세요" and
## "모두 맡기기: 보관 내역이 모두 맡겨집니다": items are collected here and move
## together. The executable scene leaves the cart out, so the full layout and
## two exact records of the complete pack supply it, as the merchant's order
## does; without them the warehouse keeps moving one item at a time.
## Left out: the fee line (Label_Cost, no fee here), "100 / 100" and the
## arrows (their meaning and motion are not in the data).
## Not in the original data, so TWILIGHT choices: a tap on a cart slot takes the
## item out, the count buttons act on the item put in last (its ring), and a
## change of mode empties the cart.
## Its own code beside the merchant's: the sale list draws text rows on a paper
## and the purchase cart belongs to shop offers; the record reader, the weight
## of the bag and the penalty rule are theirs.
const NamedTree=preload("res://scripts/ui/original_ui/source_main_named_tree.gd")
const Order=preload("res://scripts/ui/original_ui/source_store_order.gd")
const Menu=preload("res://scripts/ui/original_ui/source_main_menu_bindings.gd")
const BagUnits=preload("res://scripts/loot/carried_weight523.gd")
const ROOT="UI/Storage/Storage_All.csb"
const CART="UI/Storage/Storage_Cart.csb"
const SET="UI/Storage/Storage_CartSlot.csb"
const SLOT="UI/CommonUi/Common_Slot.csb"
const CART_NODE=46564
const STEPS=34968
const BATCH_FIND=18232
const BATCH_STORE=16360
const LIST=1964
const GAUGE=3612
const MARKER=2460
const PERCENT=992
const PENALTY=640
const PAGE_SIZE=5
const C="Cart/Store_Cart/"
const RECORDS={
	CART:[168209399,52820,"f562439c960c56ca7e14ea065745ba6d955f128cf1f3bf75a4042d8784f50e19"],
	SET:[168262254,8031,"a219a6258b92ddcfb6b20252523e19df9c9fc7a7e20740fbe081ec1062122407"],
}
## "bag" (맡기기) or "store" (찾기): one cart moves one way.
var side: String="bag"
## {name, id, row, quantity, limit}
var lines: Array[Dictionary]=[]
var chosen: Array=[]
var page: int=0
var records: Dictionary={}
var scene: Node2D
var out: Dictionary={}
var _tree: RefCounted
var _slot: Node2D
## Drawn item pictures on the shown page.
var pictures: int=0
var _owner: WeakRef
var _drag_x: float=0.0

## Reads the layout for one opening; reset() lets it go again.
func available(pack: RefCounted) -> bool:
	if not pack.has_method("layout_source"):return false
	var selection: String=OS.get_environment("TWILIGHT_SOURCE523_UI_ICONS")
	if selection.is_empty():return false
	records=Order.read_records(selection.get_base_dir().path_join("complete_pack/original_ui.json"),RECORDS)
	if records.is_empty():return false
	var layout: Dictionary=pack.layout_source(ROOT)
	if layout.is_empty() or layout.get("_source_sha256")!=pack.manifest.files.get(ROOT,{}).get("sha256"):
		records={}
		return false
	records[ROOT]=layout
	_tree=NamedTree.new(pack,{ROOT:[CART_NODE,STEPS,BATCH_FIND,BATCH_STORE],SLOT:[15728,15316,15012,9004,6880]},true)
	return true

func _reads() -> Dictionary:
	var scratch: Dictionary={}
	for member: String in records:scratch["scene|"+str(_tree.pack.get_instance_id())+"|"+member]=records[member]
	return scratch

func reset() -> void:
	side="bag"
	clear()
	scene=null
	_slot=null
	out={}
	records={}
	_tree=null

func clear() -> void:
	lines.clear()
	chosen=[]
	page=0

func shown() -> bool:
	return is_instance_valid(scene) and scene.is_visible_in_tree()

func index_of(name: String, id: String) -> int:
	for index: int in lines.size():if lines[index].name==name and lines[index].id==id:return index
	return -1

func mount(parent: Node2D, owner: Object) -> Dictionary:
	scene=null
	_slot=null
	_owner=weakref(owner)
	var spec: Dictionary={
		C+"Bg/Panel_Fx_Import":{"exclude":true},C+"Bg/Panel_Fx_Export":{"exclude":true},
		C+"Bg/Sp_Aden":{"exclude":true},C+"Bg/Sp_ClanCoin":{"exclude":true},C+"Nd_BatchInfo":{"exclude":true},C+"Label_Cost":{"exclude":true},
		C+"ListView_Cart":{"input":Callable(self,"_cart_input")},
		C+"Label_Percentage":{"role":"source_text","text":""},C+"Label_Penalty":{"role":"source_text","text":""},
		C+"Gauge_Plus":{"role":"source_percent","percent":0.0},C+"Panel_Marker":{"visible":true,"touch_enabled":false},
		"Nd_SaleButton/Btn_Self":{"activate":Callable(owner,"_cart_direct")},
		"Btn_BatchFind":{"activate":Callable(owner,"_batch_requested").bind("store")},
		"Btn_BatchStorage":{"activate":Callable(owner,"_batch_requested").bind("bag")},
	}
	for count: int in [1,10,100]:spec["Nd_SaleButton/Btn_%d" % count]={"activate":Callable(owner,"_cart_add").bind(count)}
	var paths: Dictionary={}
	var built: Dictionary=_tree.scene_of(ROOT,spec,paths,_reads())
	if not built.get("ok",false):return built
	scene=built.scene
	out=paths
	parent.add_child(scene)
	return redraw()

func stage(from: String, row: Dictionary, limit: int, quantity: int) -> void:
	if from!=side:
		side=from
		clear()
	var name: String=str(row.name)
	var id: String=str(row.get("instance_id",""))
	var line: Dictionary={"name":name,"id":id,"row":row.duplicate(true),"limit":limit,"quantity":clampi(quantity,1,limit)}
	var index: int=index_of(name,id)
	if index<0:
		lines.append(line)
		index=lines.size()-1
	else:lines[index]=line
	chosen=[name,id]
	@warning_ignore("integer_division")
	page=index/PAGE_SIZE

func remove(index: int) -> void:
	lines.remove_at(index)

## Adds to the chosen item; false when its count is already whole.
func add(count: int) -> bool:
	var line: Dictionary=lines[index_of(chosen[0],chosen[1])]
	var next: int=mini(int(line.limit),int(line.quantity)+count)
	var changed: bool=next!=int(line.quantity)
	line.quantity=next
	return changed

## Items that left their side leave the cart; a smaller stack lowers its count.
func prune(rows: Array) -> void:
	if lines.is_empty():return
	var held: Dictionary={}
	for row: Dictionary in rows:held[[str(row.name),str(row.get("instance_id",""))]]=row
	for index: int in range(lines.size()-1,-1,-1):
		var line: Dictionary=lines[index]
		if not held.has([line.name,line.id]):lines.remove_at(index);continue
		line.row=held[[line.name,line.id]].duplicate(true)
		line.limit=maxi(1,int(line.row.get("count",1)))
		line.quantity=mini(int(line.quantity),int(line.limit))

## What the shared move takes: whole rows first, so that they go in one save.
func batch() -> Array:
	var whole: Array=[]
	var parts: Array=[]
	for line: Dictionary in lines:
		var row: Dictionary=line.row.duplicate(true)
		row["count"]=int(line.quantity)
		(whole if int(line.quantity)==int(line.limit) else parts).append(row)
	return whole+parts

func redraw() -> Dictionary:
	if not is_instance_valid(scene):return {"ok":false}
	if lines.is_empty():chosen=[]
	elif chosen.is_empty() or index_of(chosen[0],chosen[1])<0:chosen=[lines.back().name,lines.back().id]
	@warning_ignore("integer_division")
	page=clampi(page,0,maxi(0,lines.size()-1)/PAGE_SIZE)
	var owner: Object=_owner.get_ref()
	if is_instance_valid(_slot):
		_slot.hide()
		_slot.queue_free()
	_slot=null
	pictures=0
	var cart: Node2D=scene.project_player([CART_NODE]).player
	if not lines.is_empty():
		var rows: Dictionary={}
		var spec: Dictionary={}
		var visible: Array=lines.slice(page*PAGE_SIZE,(page+1)*PAGE_SIZE)
		for i: int in PAGE_SIZE:
			var slot: String="Slot_"+str(i+1)
			if i>=visible.size():
				spec[slot]={"exclude":true}
				continue
			var line: Dictionary=visible[i]
			spec[slot+"/Btn"]={"activate":Callable(owner,"_cart_removed").bind(line.name,line.id)}
			spec[slot+"/Sp_IconSample"]={"role":"source_asset_slot","visible":false}
			spec[slot+"/Sp_Select"]={"visible":[line.name,line.id]==chosen}
			spec[slot+"/Text_Amount"]={"role":"source_text","visible":true,"text":owner.cart_text(line)}
		var scratch: Dictionary=_reads()
		var built: Dictionary=_tree.scene_of(SET,spec,rows,scratch)
		if not built.get("ok",false):return built
		_slot=built.scene
		var list: Node2D=cart.source_nodes[LIST]
		var size: Array=list.get_meta("source_size")
		_tree.add_row(list.get_meta("source_list_content"),SET,_slot,0,Vector2(size[0],size[1]),0.0,scratch)
		for i: int in visible.size():
			var prefix: String="Slot_"+str(i+1)+"/"
			pictures+=int(owner.cart_picture(_slot,rows,prefix,visible[i],Callable(self,"_cart_input")))
	redraw_weight()
	return {"ok":true}

## What the cart shows of its lines.
func state() -> Array:
	return lines.map(func(line: Dictionary) -> Array:return [line.name,line.id,line.quantity,line.limit])

## The gauge alone: the bag changed, the lines did not. Their slots stay, and
## with them the press of a finger that is on one.
func redraw_weight() -> void:
	if not is_instance_valid(scene):return
	var owner: Object=_owner.get_ref()
	var cart: Node2D=scene.project_player([CART_NODE]).player
	var held: Array[int]=Order.held_weight(owner)
	var weight: int=held[0]+owner.cart_weight(lines)*(-1 if side=="bag" else 1)
	var free: bool=Order.free_of_weight(owner)
	var percent: float=clampf(100.0*weight/held[1] if held[1]>0 else 0.0,0.0,100.0)
	var penalty: Dictionary=Menu.penalty_for(weight,held[1],free)
	cart.set_bound_text(PERCENT,"%.2f%%" % BagUnits.displayed_percent(weight,held[1],100))
	cart.set_bound_text(PENALTY,str(penalty.text) if penalty.get("unable",false) else "무게 패널티 없음")
	cart.set_bound_percent(GAUGE,percent)
	cart.source_nodes[MARKER].position.x=float(cart.source_nodes[GAUGE].get_meta("source_size")[0])*percent/100.0

## The horizontal ListView fits one five-slot set: a sideways drag turns it.
func _cart_input(event: InputEvent) -> void:
	if event is InputEventScreenDrag:_drag_x+=event.relative.x
	elif event is InputEventMouseMotion and (event.button_mask & MOUSE_BUTTON_MASK_LEFT)!=0:_drag_x+=event.relative.x
	elif event is InputEventScreenTouch or event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT:
		if event.pressed:
			_drag_x=0.0
			return
		if absf(_drag_x)>24.0 and not _owner.get_ref().calculator.is_open():
			page-=signi(int(_drag_x))
			redraw()

func dragged() -> bool:
	return absf(_drag_x)>12.0
