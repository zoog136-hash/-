extends RefCounted
const BagUnits=preload("res://scripts/loot/carried_weight523.gd")
## The original 523 quantity keypad (UI/CommonUi/Common_Calculator.csb): the
## count in Label_Volume, digits 0-9, ← (Btn_Back), 최대 (Btn_Max), -/+ and
## 취소 / 확 인 (Btn_Select, its Disabled look while the count is 0). The
## window only edits a count between 1 and the caller's maximum; the caller
## owns what the count buys (NPC 상점, 유료 상점). Nothing is drawn here: an
## unconnected original node keeps its authored look, the two popup effect
## projects (Fx_Popup_*) stay out.
const NamedTree=preload("res://scripts/ui/original_ui/source_main_named_tree.gd")
const PurchaseBox=preload("res://scripts/ui/original_ui/source_main_drop_popup.gd")
const Shop=preload("res://scripts/shop/source523_shop_runtime.gd")
const ROOT="UI/CommonUi/Common_Calculator.csb"
## Centre of the 1200x675 design (the other original popups' layout point).
const LAYOUT_POSITION=Vector2(600.0,-337.5)
const DIGITS: int=10
signal closed
var _pack: RefCounted
var _tree: RefCounted
var _scene: Node2D
var _out: Dictionary={}
var _accept: Callable=Callable()
var value: int=1
var maximum: int=1
## The next digit replaces the shown count (the count shown on open is a hint).
var _fresh: bool=true
var last_result: Dictionary={}
var _purchase: Dictionary={}
var by_weight: bool=false
var _count_max: int=1
var target_permille: int=0
var _percent_accept: Callable
var _picture: Callable
var _reviewing: bool=false
var _stage_order: Callable
var _serial: int=0

# The NPC row's calculator button opens weight mode. The product picture
# opens count mode. Label_Volume is text only; do not assume touchEnabled.
func use_weight(percent_accept: Callable=Callable(), picture: Callable=Callable(), preset: int=0) -> Dictionary:
	if not is_open() or int(_purchase.get("gross",0))<=0:return {"ok":false}
	by_weight=true
	if int(_purchase.get("net",0))>0:
		_percent_accept=percent_accept
		_picture=picture
		if preset in [499,829] and _percent_accept.is_valid():target_permille=preset
	maximum=_weight_ceiling(_count_max)
	# A single weight point can buy many arrows. Require explicit input.
	value=0
	_fresh=true
	return _show()

## Common_Calculator edits a count in a manual cart, including on a
## preselected MAX row. The target is a way to choose lots, never a
## different unit for digit, +/- or backspace events.
func cart_quantity(count: int, preset: int) -> Dictionary:
	if not _stage_order.is_valid() or not is_open():return _fail("source_calculator_closed")
	value=clampi(count,1,_count_max)
	if preset in [499,829] and int(_purchase.get("net",0))>0:
		target_permille=preset
		value=Shop.weight_lots(_purchase,preset)
	return _show()

func _weight_ceiling(count: int) -> int:
	var gross: int=int(_purchase.gross)
	@warning_ignore("integer_division")
	if count>9223372036854775807/gross:return 9007199254740991
	var units: int=gross*count
	var scale: int=int(_purchase.scale)
	@warning_ignore("integer_division")
	return units/scale+int(units%scale!=0)

func selected_lots() -> int:
	if target_permille>0:return Shop.weight_lots(_purchase,target_permille)
	if not by_weight:return value
	@warning_ignore("integer_division")
	return mini(_count_max,value*int(_purchase.scale)/int(_purchase.gross))

func volume_text() -> String:
	if _stage_order.is_valid() and (not by_weight or target_permille>0):return str(selected_lots())
	if _purchase.is_empty():return str(value)
	var count: int=selected_lots()
	var total: int=count*int(_purchase.bundle)
	var weight: String=String.num(float(count)*float(_purchase.gross)/float(_purchase.scale),3)
	var quantity: String="%d묶음(%d개)" % [count,total] if int(_purchase.bundle)>1 else "%d개" % total
	if target_permille>0:
		var label: String="49.9%" if target_permille==499 else "82.9%"
		return "%s · %d묶음" % [label,count] if count>0 else label+" · 0묶음"
	if by_weight and _percent_accept.is_valid() and value==0:return "MAX 49.9 / 82.9%"
	if by_weight:return "무게 ≤%d · %s" % [value,quantity]
	return "수량 %s · 무게 %s" % [quantity,weight]

func configure(pack: RefCounted) -> Dictionary:
	if pack==null or not pack.manifest.get("scenes",{}).has(ROOT):return {"ok":false,"handled":false,"code":"source_calculator_member_missing","member":ROOT}
	_pack=pack
	_tree=NamedTree.new(pack,PurchaseBox.MEMBER_SCOPES)
	return {"ok":true,"configured":true}

func is_open() -> bool:
	return is_instance_valid(_scene) and not _scene.is_queued_for_deletion()

## Opens the keypad over `parent` with the count 1..`limit`; `accept` gets the
## chosen count on 확 인.
func open(parent: Node, limit: int, accept: Callable, z: int=190, purchase: Dictionary={}, stage_order: Callable=Callable()) -> Dictionary:
	if _pack==null or not is_instance_valid(parent):return _fail("source_calculator_host_unavailable")
	close()
	# NPC, market and sale callers supply their own validated limits.
	maximum=maxi(1,limit)
	_count_max=maximum
	_purchase=purchase
	_stage_order=stage_order
	by_weight=false
	value=1
	_fresh=true
	var spec: Dictionary={}
	for name: String in ["Fx_Popup_LeftUp","Fx_Popup_RightBottom"]:spec[name]={"exclude":true}
	spec["Label_Volume"]={"role":"source_text","text":volume_text()}
	for digit: int in range(DIGITS):spec["Nd_Keypad/Btn_No_%d" % digit]={"activate":Callable(self,"press_digit").bind(digit)}
	spec["Nd_Keypad/Btn_Back"]={"activate":Callable(self,"press_back")}
	spec["Nd_Keypad/Btn_Max"]={"activate":Callable(self,"press_max")}
	spec["Btn_Minus"]={"activate":Callable(self,"step").bind(-1)}
	spec["Btn_Plus"]={"activate":Callable(self,"step").bind(1)}
	spec["Btn_Cancel"]={"activate":Callable(self,"cancel")}
	spec["Btn_Select"]={"activate":Callable(self,"select")}
	spec["Btn_Select/Normal"]={"visible":true}
	spec["Btn_Select/Disabled"]={"visible":false}
	var out: Dictionary={}
	var built: Dictionary=_tree.scene_of(ROOT,spec,out)
	if not built.get("ok",false):
		last_result=built
		return built
	_accept=accept
	_scene=built.scene
	_out=out
	_scene.position=LAYOUT_POSITION
	parent.add_child(_scene)
	_scene.z_index=z
	last_result={"ok":true,"handled":true,"member":ROOT,"maximum":maximum}
	return last_result

func close() -> void:
	editing_cart=false
	var previous: Node2D=_scene
	_scene=null
	_out={}
	_accept=Callable()
	_percent_accept=Callable()
	_picture=Callable()
	_reviewing=false
	_stage_order=Callable()
	target_permille=0
	_serial+=1
	if is_instance_valid(previous) and not previous.is_queued_for_deletion():
		previous.hide()
		previous.queue_free()

func press_digit(digit: int) -> Dictionary:
	target_permille=0
	var next: int=digit if _fresh else value*10+digit
	_fresh=false
	value=mini(next,maximum)
	return _show()

func press_back() -> Dictionary:
	target_permille=0
	_fresh=false
	@warning_ignore("integer_division")
	value=value/10
	return _show()

func press_max() -> Dictionary:
	_fresh=true
	# The two MAX presets are available on opening or clearing weight
	# input. A typed point amount retains its existing absolute MAX.
	if _stage_order.is_valid() and not by_weight and target_permille>0:
		value=selected_lots()
	elif _percent_accept.is_valid() and value==0:
		target_permille=829 if target_permille==499 else 499
	else:
		value=maximum
	return _show()

func step(delta: int) -> Dictionary:
	_fresh=true
	target_permille=0
	value=clampi(value+delta,1,maximum)
	return _show()

# A fresh weight field or a positive amount smaller than one lot must
# never remove a product. Only explicit zero on an existing cart row can.
var editing_cart: bool=false

func _remove_requested() -> bool:
	return editing_cart and _stage_order.is_valid() and not _fresh and value==0 and target_permille==0

func select() -> Dictionary:
	if selected_lots()<1 and not _remove_requested():return {"ok":true,"refused":"count_zero"}
	if not is_open():return _fail("source_calculator_closed")
	var count: int=selected_lots()
	if _reviewing:return {"ok":true,"ignored":true}
	if _stage_order.is_valid():
		var stage: Callable=_stage_order
		var target: int=target_permille
		var preview: Dictionary=_purchase
		close()
		closed.emit()
		return stage.call(count,target,preview)
	if target_permille>0:return _review(count)
	var accept: Callable=_accept
	close()
	closed.emit()
	if accept.is_valid():accept.call(count)
	return {"ok":true,"selected":count}

func _review(count: int) -> Dictionary:
	var final_units: int=int(_purchase.current)+count*int(_purchase.net)
	var percent: String=String.num(BagUnits.displayed_percent(float(final_units),float(_purchase.capacity),100),2)
	var question: String="구매 후 무게 %s%% · %d %s" % [percent,count*int(_purchase.cost),str(_purchase.currency).get_slice(" · 원본#",0)]
	var item: String="%s %d묶음 (%d개)" % [str(_purchase.name).get_slice(" · 원본#",0),count,count*int(_purchase.bundle)]
	var commit: Callable=Callable(self,"_confirm_percent").bind(_serial,count,target_permille,_purchase.duplicate())
	var spec: Dictionary=PurchaseBox.confirmation_spec(question,item,Callable(self,"cancel"),commit)
	var out: Dictionary={}
	var built: Dictionary=_tree.scene_of(PurchaseBox.BOX,spec,out)
	if not built.get("ok",false):
		_set_text("Label_Volume","확인창 없음 · 취소")
		return built
	var previous: Node2D=_scene
	_reviewing=true
	_scene=built.scene
	_out=out
	_scene.position=LAYOUT_POSITION
	_scene.z_index=previous.z_index
	previous.hide()
	previous.get_parent().add_child(_scene)
	previous.queue_free()
	if _picture.is_valid():_picture.call(_scene,out,"Nd_Result/Nd_Slot/Common_Slot/Sp_IconSample",int(_purchase.class_id))
	last_result={"ok":true,"handled":true,"member":PurchaseBox.BOX,"review":count}
	return last_result

func _confirm_percent(serial: int, count: int, target: int, preview: Dictionary) -> Dictionary:
	if serial!=_serial or not _reviewing or not is_open():return _fail("source_calculator_closed")
	var accept: Callable=_percent_accept
	close()
	closed.emit()
	if not accept.is_valid():return _fail("source_calculator_host_unavailable")
	return accept.call(count,target,preview)

func cancel() -> Dictionary:
	close()
	closed.emit()
	return {"ok":true,"cancelled":true}

func _show() -> Dictionary:
	if not is_open():return _fail("source_calculator_closed")
	var shown: Dictionary=_set_text("Label_Volume",volume_text())
	var enabled: bool=selected_lots()>=1 or _remove_requested()
	_set_visible("Btn_Select/Normal",enabled)
	_set_visible("Btn_Select/Disabled",not enabled)
	return {"ok":shown.get("ok",false),"value":value}

func _set_text(suffix: String, text: String) -> Dictionary:
	var located: Dictionary=NamedTree.locate(_scene,_out,suffix)
	if not located.get("ok",false):return located
	return located.player.set_bound_text(located.offset,text)

func _set_visible(suffix: String, shown: bool) -> void:
	var located: Dictionary=NamedTree.locate(_scene,_out,suffix)
	if located.get("ok",false):located.player.set_bound_visible(located.offset,shown)

static func _fail(code: String) -> Dictionary:
	return {"ok":false,"handled":false,"code":code}
