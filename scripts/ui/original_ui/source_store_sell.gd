extends RefCounted
## The merchant's authored sale panel (Store_All: Store_Sell's six rows with a
## check mark, name and price; Nd_SaleButton_2 +10/+100/+1000/Max; Btn_Sell
## 모두 팔기). The executable scene leaves these nodes out, so the order's full
## layout supplies them; without it the store keeps selling one item at a time.
## Store_Cart's Label_Cost shows the sum. Not in the original data, so TWILIGHT
## choices: tapping a bag item puts it on the list and tapping its row takes it
## off again, the count after the name, the last row turning the page once there
## are more than six items, and the item the count buttons act on (the one
## chosen last) in red. Listed items carry their bag slot's own ring.
const NamedTree=preload("res://scripts/ui/original_ui/source_main_named_tree.gd")
const Router=preload("res://scripts/ui/original_ui/source_button_router.gd")
const Order=preload("res://scripts/ui/original_ui/source_store_order.gd")
const Metrics=preload("res://scripts/ui/original_ui/source_font_metrics.gd")
const ROOT="UI/Store/Store_All.csb"
const PANEL=55996
const SPRITE=65024
const STEPS=37272
const SELL=33372
const SELL_ON=33992
const SELL_OFF=33424
const ROWS=6
const NAME_GAP=8.0
## A long name shrinks to this before it is cut.
const SMALLEST=0.8
const CHOSEN_RGB=[176,28,16]
const C="Store_Cart/Store_Cart/"
## {name, id, quantity, limit, route, row, unit, shown}
var lines: Array[Dictionary]=[]
var page: int=0
## [name, id] of the item the count buttons act on.
var chosen: Array=[]
var scene: Node2D
var out: Dictionary={}
var _owner: WeakRef
var _pressed: int=-1
var _at: Vector2=Vector2.ZERO

func reset() -> void:
	clear()
	scene=null
	out={}

func clear() -> void:
	lines.clear()
	chosen=[]
	page=0

func shown() -> bool:
	return is_instance_valid(scene) and scene.visible

func index_of(name: String, id: String) -> int:
	for index: int in lines.size():if lines[index].name==name and lines[index].id==id:return index
	return -1

func payment() -> int:
	return lines.reduce(func(sum: int, line: Dictionary) -> int:return sum+int(line.unit)*int(line.quantity),0)

func mount(pack: RefCounted, parent: Node2D, owner: Object) -> Dictionary:
	scene=null
	_owner=weakref(owner)
	var spec: Dictionary={
		"Store_Sell":{"visible":true},
		"Nd_SaleButton_2":{"visible":true},"Nd_Button":{"visible":true},
		"Nd_SaleButton_2/Btn_Max_Sell":{"activate":Callable(self,"_add").bind(-1)},
		"Store_Cart":{"visible":true},C+"Bg/Sp_Payment":{"exclude":true},C+"Panel_Marker":{"visible":true,"touch_enabled":false},
		C+"Label_Percentage":{"role":"source_text","text":""},C+"Label_Penalty":{"role":"source_text","text":""},
		C+"Label_Cost":{"role":"source_text","text":""},C+"Gauge_Plus":{"role":"source_percent","percent":0.0},
		"Btn_Sell":{"visible":true,"activate":Callable(owner,"_batch_review"),"displaystate":false},
		"Btn_Sell/Normal":{"visible":false},"Btn_Sell/Disabled":{"visible":true},
	}
	for count: int in [10,100,1000]:spec["Nd_SaleButton_2/Btn_%d" % count]={"activate":Callable(self,"_add").bind(count)}
	for index: int in range(1,ROWS+1):
		var row: String="Nd_List_%d" % index
		spec[row]={"visible":false}
		spec[row+"/Img_Check"]={"visible":true}
		spec[row+"/Label_Name"]={"role":"source_text","text":""}
		spec[row+("/Label_Price_1" if index==1 else "/Label_Price")]={"role":"source_text","text":""}
	# The first row's struck-out second price is a price event's.
	spec["Nd_List_1/Img_Line"]={"exclude":true}
	spec["Nd_List_1/Label_Price_2"]={"exclude":true}
	var paths: Dictionary={}
	var built: Dictionary=NamedTree.new(pack,{ROOT:[PANEL,STEPS,SELL,Order.CART_NODE]},true).scene_of(ROOT,spec,paths,owner.order.reads())
	if not built.ok:return built
	scene=built.scene
	out=paths
	parent.add_child(scene)
	# The authored rows take no touch; a clear area over the panel does.
	var panel: Node2D=scene.source_nodes[SPRITE]
	var size: Array=panel.get_meta("source_size",[337,416])
	var area:=Control.new()
	area.size=Vector2(size[0],size[1])
	area.position=panel.position-area.size*0.5
	area.mouse_filter=Control.MOUSE_FILTER_STOP
	Router.connect_list_input(area,Callable(self,"_input"))
	scene.add_child(area)
	redraw()
	return {"ok":true}

## Stages `quantity` of a bag row; a row already listed takes the new count.
func stage(row: Dictionary, decision: Dictionary, limit: int, quantity: int, shown: String) -> void:
	var name: String=str(row.name)
	var id: String=str(row.get("instance_id",""))
	var index: int=index_of(name,id)
	var quote: Dictionary=decision.quote
	var line: Dictionary={"name":name,"id":id,"quantity":clampi(quantity,1,limit),"limit":limit,"route":decision.route,"row":row.duplicate(true),"shown":shown,"unit":int(quote.get("unit",quote.get("unit_price",0)))}
	if index<0:
		lines.append(line)
		index=lines.size()-1
	else:lines[index]=line
	chosen=[name,id]
	page=index/_per_page()
	redraw()

func remove(index: int) -> void:
	lines.remove_at(index)
	_keep_chosen()
	redraw()

func _keep_chosen() -> void:
	if lines.is_empty():chosen=[]
	elif chosen.is_empty() or index_of(chosen[0],chosen[1])<0:chosen=[lines.back().name,lines.back().id]

## +10/+100/+1000/Max act on the chosen item; a press that changes nothing says
## why.
func _add(count: int) -> Dictionary:
	var owner: Object=_owner.get_ref()
	if owner.calculator.is_open():return {"ok":true,"ignored":true}
	if lines.is_empty():
		owner._hud.get_ref().show_message("먼저 소지품에서 판매할 아이템을 선택하세요")
		return {"ok":true,"empty":true}
	var index: int=index_of(chosen[0],chosen[1])
	var line: Dictionary=lines[index]
	var next: int=line.limit if count<0 else mini(line.limit,int(line.quantity)+count)
	if next==int(line.quantity):owner._hud.get_ref().show_message("%s · %s" % [line.shown,"한 개씩 판매합니다" if int(line.limit)==1 else "가진 %s개를 모두 담았습니다" % owner.price_text(int(line.limit))])
	line.quantity=next
	page=index/_per_page()
	redraw()
	return {"ok":true,"quantity":next}

func _per_page() -> int:
	return ROWS if lines.size()<=ROWS else ROWS-1

func _pages() -> int:
	return maxi(1,ceili(float(lines.size())/_per_page()))

func redraw() -> void:
	if not is_instance_valid(scene):return
	_keep_chosen()
	page=clampi(page,0,_pages()-1)
	var per: int=_per_page()
	for index: int in ROWS:
		var row: String="Nd_List_%d/" % (index+1)
		var at: int=page*per+index
		var turning: bool=lines.size()>ROWS and index==ROWS-1
		var filled: bool=turning or index<per and at<lines.size()
		_node_visible("Nd_List_%d" % (index+1),filled)
		if not filled:continue
		_node_visible(row+"Img_Check",not turning)
		var price: String="" if turning else _owner.get_ref().price_text(int(lines[at].unit)*int(lines[at].quantity))
		var price_at: Node2D=_text(row+("Label_Price_1" if index==0 else "Label_Price"),price)
		var name_at: Node2D=_text(row+"Label_Name","")
		var label: String="다음 (%d/%d) · 모두 %d건" % [page+1,_pages(),lines.size()] if turning else _shown(lines[at])
		var red: Array=CHOSEN_RGB if not turning and [lines[at].name,lines[at].id]==chosen else []
		_color(row+("Label_Price_1" if index==0 else "Label_Price"),red)
		_color(row+"Label_Name",red)
		var font: FontFile=name_at.get_meta("source_text").original_font
		var size: int=int(name_at.get_meta("source_text").original_options.fontSize)
		var room: float=price_at.position.x-name_at.position.x-NAME_GAP-Metrics.width(font,price,int(price_at.get_meta("source_text").original_options.fontSize))
		# The name node stands at its left edge: shrinking keeps it there.
		var small: float=clampf(room/maxf(1.0,Metrics.width(font,label,size)),SMALLEST,1.0)
		name_at.scale=Vector2.ONE*small
		_text(row+"Label_Name",_fitted(font,size,label,room/small))
	var ready: bool=not lines.is_empty()
	scene.set_bound_displaystate(SELL,ready)
	scene.set_bound_visible(SELL_ON,ready)
	scene.set_bound_visible(SELL_OFF,not ready)
	var owner: Object=_owner.get_ref()
	var held: Array[int]=Order.held_weight(owner)
	Order.fill_cart(scene.project_player([Order.CART_NODE]).player,held[0],held[1],owner.price_text(payment())+(" 아데나" if ready else ""),Order.free_of_weight(owner))

func _shown(line: Dictionary) -> String:
	return str(line.shown)+(" ×"+_owner.get_ref().price_text(int(line.quantity)) if int(line.limit)>1 else "")

## The count stays readable: a long name is cut before it. The question before
## the sale has every name in full.
static func _fitted(font: FontFile, size: int, label: String, room: float) -> String:
	if Metrics.width(font,label,size)<=room:return label
	var at: int=label.rfind(" ×")
	var tail: String="…"+(label.substr(at) if at>0 else "")
	var head: String=label.left(at) if at>0 else label
	# "+N" is never cut either.
	var kept: int=label.find(" ")+1 if label.begins_with("+") else 0
	while head.length()>kept and Metrics.width(font,head+tail,size)>room:head=head.left(-1)
	return head.strip_edges(false)+tail

## Cuts a one-line label's text to its authored width.
static func fit_label(root: Node2D, paths: Dictionary, suffix: String, value: String) -> void:
	var found: Dictionary=NamedTree.locate(root,paths,suffix)
	var label: Node2D=found.player.source_nodes[found.offset].get_meta("source_text")
	var fitted: String=_fitted(label.original_font,int(label.original_options.fontSize),value,label.original_size.x)
	if fitted!=value:found.player.set_bound_text(found.offset,fitted)

func _text(suffix: String, value: String) -> Node2D:
	var found: Dictionary=NamedTree.locate(scene,out,suffix)
	found.player.set_bound_text(found.offset,value)
	return found.player.source_nodes[found.offset]

func _color(suffix: String, rgb: Array) -> void:
	var found: Dictionary=NamedTree.locate(scene,out,suffix)
	found.player.set_bound_color(found.offset,rgb)

func _node_visible(suffix: String, value: bool) -> void:
	var found: Dictionary=NamedTree.locate(scene,out,suffix)
	found.player.set_bound_visible(found.offset,value)

## The viewport point's row (0..5), or -1.
func _row_at(point: Vector2) -> int:
	for index: int in ROWS:
		var found: Dictionary=NamedTree.locate(scene,out,"Nd_List_%d/Label_Name" % (index+1))
		var node: Node2D=found.player.source_nodes[found.offset]
		var frame: Transform2D=node.get_global_transform_with_canvas()
		if node.is_visible_in_tree() and absf(point.y-frame.origin.y)<=14.0*frame.get_scale().y:return index
	return -1

func _input(event: InputEvent) -> void:
	if not (event is InputEventScreenTouch or event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT):return
	if event.pressed:
		_pressed=_row_at(event.position)
		_at=event.position
		return
	var index: int=_pressed
	_pressed=-1
	if index<0 or event.position.distance_to(_at)>12.0 or _row_at(event.position)!=index or event is InputEventScreenTouch and event.canceled:return
	if _owner.get_ref().calculator.is_open():return
	if lines.size()>ROWS and index==ROWS-1:
		page=(page+1)%_pages()
		redraw()
		return
	var at: int=page*_per_page()+index
	if at<lines.size():
		remove(at)
		_owner.get_ref()._sell_list_changed()
