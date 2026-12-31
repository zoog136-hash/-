extends RefCounted
## Manual NPC purchases. The installed 523 icon pack includes a second,
## decoded UI manifest. Read only four exact scene records, never parse the
## complete 193 MB file or import an icon pack's general scene registry.
const BagUnits=preload("res://scripts/loot/carried_weight523.gd")
const NamedTree=preload("res://scripts/ui/original_ui/source_main_named_tree.gd")
const Menu=preload("res://scripts/ui/original_ui/source_main_menu_bindings.gd")
const ROOT="UI/Store/Store_All.csb"
const LIST="UI/Store/Store_Sale.csb"
const ROW="UI/Store/Store_SaleItemList.csb"
const CART="UI/Store/Store_Cart.csb"
const SET="UI/Store/Store_SlotSet_Cart.csb"
const SLOT="UI/CommonUi/Common_Slot.csb"
const P="Store_Sale/Nd_Sale/"
const C="Store_Cart/Store_Cart/"
const TABS={"all":"Btn_All","equip":"Btn_Item","etc":"Btn_Etc"}
# Byte offset, length, SHA-256 of the exact JSON object. Each digest also
# covers the original CSB SHA, layout, animations and resource references.
const RECORDS={
	LIST:[168811897,60459,"589f3dedb9088516c92f1396a3f1edef7a73db2631cc10075b32823cb522e262"],
	ROW:[168931420,36024,"c10d861fd6bc538f694d5562572a792497131d06a9c070b482e9d42b6a0600ad"],
	CART:[168741721,19229,"c1e807ca2dfb59a7cc811b73aedc2220dab6d6d4f37b915c00c29270b0a67ca1"],
	SET:[168973042,8031,"a219a6258b92ddcfb6b20252523e19df9c9fc7a7e20740fbe081ec1062122407"],
}
var records: Dictionary={}
var tab: String="all"
const Shop=preload("res://scripts/shop/source523_shop_runtime.gd")
const PAGE_SIZE=5
const CART_NODE=66852
## Store_Sale, its cart, +10/+100/+1000 and 모두 구매: the sale list has its own.
const PURCHASE_NODES: Array[int]=[66288,CART_NODE,54356,52960,51556,35228]
var lines: Dictionary={}
var pending: Dictionary={}
var page: int=0
var _drag_x: float=0.0
var _owner: WeakRef
var scene: Node2D
var out: Dictionary={}
var _slot: Node2D
var _pack_id: String=""
var _tree: RefCounted

static func read_records(path: String, wanted: Dictionary=RECORDS) -> Dictionary:
	var file:=FileAccess.open(path,FileAccess.READ)
	if file==null:return {}
	var result: Dictionary={}
	for member: String in wanted:
		var span: Array=wanted[member]
		if file.get_length()<int(span[0])+int(span[1]):return {}
		file.seek(span[0])
		var bytes: PackedByteArray=file.get_buffer(span[1])
		var digest:=HashingContext.new()
		digest.start(HashingContext.HASH_SHA256)
		digest.update(bytes)
		if digest.finish().hex_encode()!=span[2]:return {}
		var record: Variant=JSON.parse_string(bytes.get_string_from_utf8())
		if not record is Dictionary or not record.get("nodeTree") is Dictionary:return {}
		result[member]=record
	return result

func available(pack: RefCounted) -> bool:
	if not pack.has_method("layout_source"):return false
	var selection: String=OS.get_environment("TWILIGHT_SOURCE523_UI_ICONS")
	if selection.is_empty():return false
	var key: String=str(pack.get_instance_id())+"|"+str(pack.manifest_sha256)+"|"+selection
	if key!=_pack_id:
		_pack_id=key
		records={}
		if pack.manifest.files.get(ROOT,{}).get("sha256")!="fb2a67543f60e42caa675d8e0b9f1d3834f78c1e2a85645f424da3ef5cbf7c05":return false
		records=read_records(selection.get_base_dir().path_join("complete_pack/original_ui.json"))
		if records.is_empty():return false
		var layout: Dictionary=pack.layout_source(ROOT)
		if layout.get("_source_sha256")!=pack.manifest.files[ROOT].sha256:
			records={}
			return false
		records[ROOT]=layout
		_tree=NamedTree.new(pack,{ROOT:[66288,66852,35228,54356,52960,51556],SLOT:[15728,15316,15012,9004,6880]},true)
	return not records.is_empty()

func reads() -> Dictionary:
	var scratch: Dictionary={}
	for member: String in records:
		scratch["scene|"+str(_tree.pack.get_instance_id())+"|"+member]=records[member]
	return scratch

func reset() -> void:
	tab="all"
	lines={}
	pending={}
	page=0
	_owner=null
	scene=null
	_slot=null
	out={}

func mount(parent: Node2D, owner: Object) -> Dictionary:
	var spec: Dictionary={
		"Store_Sale":{"visible":true},"Store_Cart":{"visible":true},
		P+"ToolTip":{"exclude":true},P+"Nd_Notice":{"visible":owner._goods.is_empty()},
		P+"ListView":{"input":Callable(owner,"_list_input")},
		C+"ListView_Cart":{"input":Callable(self,"_cart_input")},
		C+"Bg/Sp_Payment":{"exclude":true},
		C+"Label_Percentage":{"role":"source_text","text":""},
		C+"Label_Penalty":{"role":"source_text","text":""},
		C+"Label_Cost":{"role":"source_text","text":""},
		C+"Gauge_Plus":{"role":"source_percent","percent":0.0},
		C+"Panel_Marker":{"visible":true,"touch_enabled":false},
		"Btn_Confirm":{"activate":Callable(owner,"_confirm_order"),"displaystate":false},
		"Btn_Confirm/Normal":{"visible":false},"Btn_Confirm/Disabled":{"visible":true},
	}
	for count: int in [10,100,1000]:
		spec["Btn_"+str(count)]={"activate":Callable(owner,"_order_count").bind(count),"displaystate":false}
	for key: String in TABS:
		spec[P+"Tab/"+TABS[key]+"_On"]={"visible":tab==key}
		spec[P+"Tab/"+TABS[key]+"_Off"]={"visible":tab!=key,"activate":Callable(owner,"_purchase_tab").bind(key)}
	var paths: Dictionary={}
	var built: Dictionary=_tree.scene_of(ROOT,spec,paths,reads())
	if not built.ok:return built
	scene=built.scene
	out=paths
	parent.add_child(scene)
	_slot=null
	_owner=weakref(owner)
	return _redraw(owner)

# The horizontal ListView viewport fits one original five-slot set.
func _cart_input(event: InputEvent) -> void:
	if event is InputEventScreenDrag:
		_drag_x+=event.relative.x
	elif event is InputEventScreenTouch:
		if not event.pressed and not event.canceled and absf(_drag_x)>24 and _owner!=null:
			var owner: Object=_owner.get_ref()
			@warning_ignore("integer_division")
			var next: int=clampi(page-signi(int(_drag_x)),0,maxi(0,lines.size()-1)/PAGE_SIZE)
			if next!=page and owner!=null and not owner.calculator.is_open():
				var previous: int=page
				page=next
				if not _redraw(owner).ok:page=previous
		_drag_x=0.0

## Store_Cart's weight line and total. `free`: the character attacks and casts at
## any weight (free_of_weight).
static func fill_cart(cart: Node2D, weight: int, capacity: int, cost: String, free: bool) -> void:
	var percent: float=100.0*weight/capacity if capacity>0 else 0.0
	var penalty: Dictionary=Menu.penalty_for(weight,capacity,free)
	var label: String=str(penalty.text) if penalty.get("unable",false) else "무게 패널티 없음"
	cart.set_bound_text(968,"%.3f%%" % BagUnits.displayed_percent(weight,capacity,1000))
	cart.set_bound_text(616,label)
	cart.set_bound_text(220,cost)
	cart.set_bound_percent(2588,clampf(percent,0.0,100.0))
	# The marker follows the authored 296px loading bar, at its actual scale.
	var width: float=float(cart.source_nodes[2588].get_meta("source_size")[0])
	cart.source_nodes[1420].position.x=width*clampf(percent/100.0,0.0,1.0)

func display(weight: int, capacity: int, cost: String, ready: bool) -> void:
	fill_cart(scene.project_player([CART_NODE]).player,weight,capacity,cost,free_of_weight(_owner.get_ref() if _owner!=null else null))
	for offset: int in [54356,52960,51556,35228]:scene.set_bound_displaystate(offset,ready)
	scene.set_bound_visible(35852,ready)
	scene.set_bound_visible(35280,not ready)

func stage_order(owner: Object, id: int, count: int, target: int, limits: Dictionary) -> Dictionary:
	if count<0 or count>int(limits.maximum) or (count==0 and not lines.has(id)):return {"ok":false}
	var next: Dictionary=lines.duplicate()
	var active: Dictionary={}
	if count==0:
		next.erase(id)
		if not next.is_empty():
			var last: Dictionary=next.values().back()
			var remaining: Dictionary=Shop.cart_limits(last.raw,next,last.id)
			if not remaining.ok:return remaining
			active={"id":last.id,"count":last.count,"target":0,"most":last.get("most",false),"limits":remaining,"raw":last.raw}
	else:
		# `most`: chosen as MAX or a weight share. The payment may buy a few less.
		active={"id":id,"count":count,"target":target,"most":target!=0 or count>1 and count==int(limits.maximum),"limits":limits,"raw":limits.raw}
	if not active.is_empty():next[active.id]=active
	var previous: Dictionary=lines
	var prior: Dictionary=pending
	var old_page: int=page
	lines=next
	pending=active
	@warning_ignore("integer_division")
	page=0 if pending.is_empty() else lines.keys().find(pending.id)/PAGE_SIZE
	var result: Dictionary=_redraw(owner)
	if not result.ok:
		lines=previous
		pending=prior
		page=old_page
		return result
	# A previous MAX becomes a fixed, displayed count on the next edit.
	if not prior.is_empty():prior.target=0
	return {"ok":true,"staged":count}

static func free_of_weight(owner: Object) -> bool:
	var hud: Object=owner._hud.get_ref() if owner!=null else null
	return hud!=null and hud.lineage_inventory_ui.character_state.get(Menu.WEIGHT_RULE.FREE_KEY,false)

## The bag's weight and limit, in fill_cart's units.
static func held_weight(owner: Object) -> Array[int]:
	var state: Dictionary=owner._hud.get_ref().lineage_inventory_ui.character_state
	return [roundi(float(state.get("carried_points",state.get("current_weight",0)))*1000000),int(state.get("max_weight",state.get("carrying_capacity",0)))*1000000]

func _redraw(owner: Object) -> Dictionary:
	if lines.is_empty():
		if is_instance_valid(_slot):
			_slot.hide()
			_slot.queue_free()
			_slot=null
		var held: Array[int]=held_weight(owner)
		display(held[0],held[1],"0",false)
		return {"ok":true}
	var rows: Dictionary={}
	var spec: Dictionary={}
	var visible: Array=lines.values().slice(page*PAGE_SIZE,(page+1)*PAGE_SIZE)
	for i: int in PAGE_SIZE:
		var slot: String="Slot_"+str(i+1)
		if i>=visible.size():
			spec[slot]={"exclude":true}
			continue
		var line: Dictionary=visible[i]
		spec[slot+"/Btn"]={"activate":Callable(owner,"_buy_requested").bind(-1,false,line.id)}
		spec[slot+"/Sp_IconSample"]={"role":"source_asset_slot","visible":false}
		spec[slot+"/Sp_Select"]={"visible":false}
		spec[slot+"/Text_Amount"]={"role":"source_text","visible":true,"text":owner.price_text(int(line.count)*int(line.raw.bundle))}
	var scratch: Dictionary=reads()
	var built: Dictionary=_tree.scene_of(SET,spec,rows,scratch)
	if not built.ok:return built
	var list: Node2D=scene.project_player([66852]).player.source_nodes[2956]
	var content: Node2D=list.get_meta("source_list_content")
	if is_instance_valid(_slot):
		_slot.hide()
		_slot.queue_free()
	_slot=built.scene
	var size: Array=list.get_meta("source_size")
	_tree.add_row(content,SET,_slot,0,Vector2(size[0],size[1]),0.0,scratch)
	owner._route_slots(_slot)
	for i: int in visible.size():
		var prefix: String="Slot_"+str(i+1)+"/"
		owner._class_picture(_slot,rows,prefix+"Sp_IconSample",int(visible[i].raw.class_id))
		owner.forward_drag(_slot,rows,prefix+"Btn",Callable(self,"_cart_input"))
	var total: int=0
	var carried: int=pending.raw.current
	for line: Dictionary in lines.values():
		total+=int(line.count)*int(line.raw.cost)
		carried+=int(line.count)*int(line.raw.net)
	display(carried,int(pending.raw.capacity),owner.price_text(total)+" "+str(pending.raw.currency).get_slice(" · 원본#",0),true)
	return {"ok":true}
