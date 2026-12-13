extends RefCounted
## Manual NPC purchases. The installed 523 icon pack includes a second,
## decoded UI manifest. Read only four exact scene records, never parse the
## complete 193 MB file or import an icon pack's general scene registry.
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
var pending: Dictionary={}
var scene: Node2D
var out: Dictionary={}
var _slot: Node2D
var _pack_id: String=""
var _tree: RefCounted

static func read_records(path: String) -> Dictionary:
	var file:=FileAccess.open(path,FileAccess.READ)
	if file==null:return {}
	var result: Dictionary={}
	for member: String in RECORDS:
		var span: Array=RECORDS[member]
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
	pending={}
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
	pending={}
	var state: Dictionary=owner._hud.get_ref().lineage_inventory_ui.character_state
	var capacity: int=int(state.get("max_weight",state.get("carrying_capacity",0)))
	var weight: float=float(state.get("carried_points",state.get("current_weight",0)))
	display(roundi(weight*1000000),capacity*1000000,"0",false)
	return {"ok":true}

func _cart_input(_event: InputEvent) -> void:
	pass # A single checked order occupies one row, with no scroll range.

func display(weight: int, capacity: int, cost: String, ready: bool) -> void:
	var percent: float=100.0*weight/capacity if capacity>0 else 0.0
	var penalty: Dictionary=Menu.penalty_for(weight,capacity)
	var label: String="무게 패널티 없음" if float(penalty.get("speed",1.0))>=1.0 else str(penalty.text)
	var cart: Node2D=scene.project_player([66852]).player
	cart.set_bound_text(968,"%.3f%%" % percent)
	cart.set_bound_text(616,label)
	cart.set_bound_text(220,cost)
	cart.set_bound_percent(2588,clampf(percent,0.0,100.0))
	for offset: int in [54356,52960,51556,35228]:scene.set_bound_displaystate(offset,ready)
	# The marker follows the authored 296px loading bar, at its actual scale.
	var width: float=float(cart.source_nodes[2588].get_meta("source_size")[0])
	cart.source_nodes[1420].position.x=width*clampf(percent/100.0,0.0,1.0)
	scene.set_bound_visible(35852,ready)
	scene.set_bound_visible(35280,not ready)

func stage_order(owner: Object, index: int, count: int, target: int, limits: Dictionary) -> Dictionary:
	if count<1 or count>int(limits.maximum):return {"ok":false}
	var rows: Dictionary={}
	var spec: Dictionary={"Slot_2":{"exclude":true},"Slot_3":{"exclude":true},"Slot_4":{"exclude":true},"Slot_5":{"exclude":true},
		"Slot_1/Btn":{"activate":Callable(owner,"_buy_requested").bind(index,true)},
		"Slot_1/Sp_IconSample":{"role":"source_asset_slot","visible":false},
		"Slot_1/Sp_Select":{"visible":false},
		"Slot_1/Text_Amount":{"role":"source_text","visible":true,"text":owner.price_text(count*int(limits.bundle))}}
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
	owner._class_picture(_slot,rows,"Slot_1/Sp_IconSample",int(limits.class_id))
	pending={"index":index,"id":owner._goods[index].id,"count":count,"target":target,"limits":limits.duplicate(true)}
	display(int(limits.current)+count*int(limits.net),int(limits.capacity),owner.price_text(count*int(limits.cost))+" "+str(limits.currency).get_slice(" · 원본#",0),true)
	return {"ok":true,"staged":count}
