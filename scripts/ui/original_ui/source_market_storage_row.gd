extends RefCounted
## Shop_Tab_Storage_ItemList is a vertical 1167 x 470 ListView.
## Shop_List_Storage owns the five Common_Slot projects and 받 기 button.
const Scene=preload("res://scripts/ui/original_ui/sprite_scene.gd")
const Slots=preload("res://scripts/ui/original_ui/source_main_inventory_slots.gd")
const Images=preload("res://scripts/ui/source523_image_assets.gd")
const Native=preload("res://scripts/ui/original_ui/source_native_icon_scenes.gd")
const Pack=preload("res://scripts/ui/original_ui/source_pack.gd")
const MEMBER="UI/Shop/Shop_List_Storage.csb"
const OFFSET=159579349
const LENGTH=18151
const DIGEST="6dd2935e18652c93818b4384827530a1bfa6c5ce7083ce4b24970712aa544a73"
const HEIGHT=102.0
const VIEW=470.0
const TITLE=3616
const TAKE=236
const PROJECTS: Array[int]=[2536,2268,2000,1732,1464]
const ITEM=4
const INTANGIBLE=34
const MILEAGE=1
const DIAMOND=2
# 523 Currency 4 (Gem), CurrencyUnitClass 45 -> IntangibleItemClass 2.
const CURRENCY=201
const GEM=4

static func record(path: String) -> Dictionary:
	var stream:=FileAccess.open(path,FileAccess.READ)
	if stream==null or stream.get_length()<OFFSET+LENGTH:return {}
	stream.seek(OFFSET)
	var bytes:=stream.get_buffer(LENGTH)
	if bytes.size()!=LENGTH or Pack._sha256(bytes)!=DIGEST:return {}
	return JSON.parse_string(bytes.get_string_from_utf8())

static func parts(order: Dictionary) -> Dictionary:
	var title:=str(order.get("display_name","")).strip_edges()
	if title.is_empty() or order.get("status")!="pending":return {}
	var items: Array[Dictionary]=[]
	for token: Dictionary in order.get("goods",[]):
		if int(token.get("amount",0))<=0:return {}
		if token.get("unit_id")==ITEM and int(token.get("class_id",0))>0:
			items.append(token)
		elif token.get("unit_id")==INTANGIBLE and token.get("class_id")==MILEAGE:
			# The A2 item icon selection contains no mileage icon. Never
			# substitute a physical item for this separate wallet credit.
			title+=" · 마일리지 %d"%int(token.amount)
		else:return {}
	if items.is_empty() or items.size()>PROJECTS.size():return {}
	return {"items":items,"title":title}

static func build(pack: RefCounted, hud: Node, reads: Dictionary, order: Dictionary, action: Callable, drag: Callable) -> Node2D:
	var display:=parts(order)
	if display.is_empty():return null
	var scope: Array[int]=[152,4132,TITLE,TAKE,284]
	var bindings: Dictionary={
		152:{"input":drag},
		TITLE:{"role":"source_text","text":display.title},
		TAKE:{"role":"button","activate":action},
		284:{"role":"static_source_text"}}
	# Icon_Diamond and Label_Volume cannot represent an Adena payment.
	var paid: Dictionary=order.get("payment",{})
	var diamond: bool=(paid.get("unit_id")==INTANGIBLE and paid.get("class_id")==DIAMOND) or (paid.get("unit_id")==CURRENCY and paid.get("class_id")==GEM)
	if diamond and int(paid.get("amount",0))>0:
		scope.append(3180)
		scope.append(2804)
		bindings[2804]={"role":"source_text","text":str(int(paid.amount))}
	for i: int in display.items.size():
		scope.append(PROJECTS[i])
		bindings[PROJECTS[i]]={"role":"project","source_node_offsets":[Slots.BACKGROUND,Slots.ICON,Slots.AMOUNT],
			"bindings":{Slots.ICON:{"role":"source_asset_slot","visible":false},
				Slots.AMOUNT:{"role":"source_text","visible":true,"text":str(int(display.items[i].amount))}}}
	var row:=Scene.new()
	var built: Dictionary=row.configure_nodes(pack,MEMBER,scope,bindings,"",reads)
	if not built.ok:
		row.free()
		return null
	for i: int in display.items.size():
		var project: Dictionary=row.project_player([PROJECTS[i]])
		var icon:=Images.describe_item_class(int(display.items[i].class_id))
		if not project.ok or not Native.show_item(project.player,Slots.ICON,icon,hud):
			row.free()
			return null
	return row
