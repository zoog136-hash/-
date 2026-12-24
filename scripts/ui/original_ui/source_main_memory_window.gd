extends "res://scripts/ui/original_ui/source_main_window_kit.gd"
const FeatureReview=preload("res://scripts/ui/original_ui/source_main_awakening_review.gd")
## The original 523 나의 기억장소 window: Memory_All (frame, title, close) over
## the existing remembered locations (growth.travel: 에바 III 순간이동 조종,
## marks / quote / travel / forget). Opened where the game opens its 기억 장소
## page (a teleport scroll or spell with the control, or the growth page).
## - Each mark is one Memory_List row (name; its region in Label_Name). A tap
##   selects it (Btn_Pressed, the original teleport mark). With a teleport
##   source a tap on the selected row quotes the existing travel (cost, MP,
##   region entry) behind the HUD confirmation and runs
##   growth.travel.travel, which repeats every check, pays and saves.
##   In browse mode edit a selected row to move it, then save or cancel.
## - 삭제 forgets the selected mark (growth.travel.forget, confirmed); unselected 편집
##   and the minimap's 기억 button ask for a name in the original input box and
##   remember the current position under it; the count shows n/limit.
## - 이름 변경 asks for the selected mark's new name in the same box
##   (growth.travel.rename: the remember() name rule, validated save).
## - The TWILIGHT 기억 장소 page stays for a pack without that box.
## Left empty (no TWILIGHT feature): 혈맹 기억장소 (tab and Btn_ClanMemory),
## 공유, the slot extension row and random teleport row.
const ROOT="UI/FloatingUi/Memory_All.csb"
const ROW="UI/FloatingUi/Memory_List.csb"
const NameInput=preload("res://scripts/ui/original_ui/source_main_name_input.gd")
## UITextData 173, 204, 191.
const REMEMBER_TITLE="현재 장소를 기억하겠습니까?"
const RENAME_TITLE="기억 슬롯의 이름을 변경하시겠습니까?"
const FORGET_TEXT="선택한 기억 장소를 삭제 하시겠습니까?"
var source: Dictionary={}
var origin: String=""
var selected: int=-1
var _destination: int=-1
var _order_revision: int=-1
var _row_buttons: Array[Node]=[]
## Each row's [scene, out] of the shown list.
var _row_places: Array=[]
var _drag_start: Vector2

func _reset_order() -> void:
	_destination=-1
	_order_revision=-1
	_row_buttons.clear()

func close() -> void:
	_reset_order()
	_row_places.clear()
	super.close()

func required_members() -> Array[String]:
	return [ROOT,ROW]

func _root_member() -> String:
	return ROOT

## Memory_All_Layout sits at (191.3, 345) in FloatingUiScene.
func _root_position() -> Vector2:
	return Vector2(191.3,-345.0)

func _travel() -> Object:
	var owner: Object=world()
	var growth: Variant=owner.get("growth") if owner!=null else null
	return growth.get("travel") if growth is Object else null

func open(parent: Node, request: Dictionary={}) -> Dictionary:
	var travel: Object=_travel()
	if travel==null:return _fail("source_memory_window_runtime_unavailable")
	_reset_order()
	source=request.duplicate(true)
	origin=str(world().get("active_map_id"))
	selected=-1
	return open_window(parent)

func _revision() -> int:
	return int(_travel().runtime.state.get("revision",0))

## The area of a remembered spot on the current map; another map's own name.
func _region(mark: Dictionary) -> String:
	var field: Variant=world().get("field_map")
	var at: Variant=mark.get("position")
	if field is Object and at is Array and mark.get("map_id")==world().get("active_map_id") and mark.get("layout_key")==_travel().layout_key():
		var region: Dictionary=field.region_at(Vector2(float(at[0]),float(at[1])))
		if not str(region.get("name","")).is_empty():return str(region.name)
	var maps: Variant=world().get("maps_by_id")
	var entry: Variant=maps.get(str(mark.get("map_id","")),{}) if maps is Dictionary else {}
	return str(entry.get("name",mark.get("map_id",""))) if entry is Dictionary else str(mark.get("map_id",""))

func _spec() -> Dictionary:
	var travel: Object=_travel()
	var marks: Array=travel.marks()
	var spec: Dictionary={}
	spec["Btn_Close"]={"activate":Callable(self,"_close_requested")}
	for name: String in ["Tab","Btn_ClanMemory","Menu_Button/Btn_Share","Nd_Number/Sp_Icon","Nd_Number/Sp_Icon_Normal"]:spec[name]={"exclude":true}
	var limit: int=int(travel.POLICY.get("bookmark_limit",0))
	spec["Nd_Number/Text_Number"]={"role":"source_text","text":"%d/%d" % [marks.size(),limit]}
	var scroll: bool=str(source.get("kind",""))=="scroll"
	var owned: int=int(world().get("inventory").get(str(source.get("name","")),0)) if scroll else 0
	spec["Nd_Number/Sp_Icon_Teleport"]={"visible":scroll}
	spec["Nd_Number/Text_Number_1"]={"role":"source_text","text":_number(owned),"visible":scroll}
	spec["Nd_Notice"]={"visible":marks.is_empty()}
	if _destination>=0 and _order_revision!=_revision():
		_reset_order()
		selected=-1
	if _destination>=0:
		for path: String in ["Menu_Button/Btn_Move","Menu_Button/Btn_Delete","Menu_Button/Btn_Edit"]:spec[path]={"exclude":true}
		spec["Btn_Cancel"]={"visible":true,"activate":Callable(self,"_cancel_order")}
		spec["Menu_Button/Btn_Save"]={"visible":true,"activate":Callable(self,"_save_order")}
		return spec
	spec["Btn_Cancel"]={"exclude":true}
	spec["Menu_Button/Btn_Save"]={"exclude":true}
	var chosen: bool=selected>=0 and selected<marks.size()
	spec["Menu_Button/Btn_Move"]={"activate":Callable(self,"_edit")}
	spec["Menu_Button/Btn_Delete"]={"activate":Callable(self,"_forget")}
	spec["Btn_Delete/Normal"]={"visible":chosen}
	spec["Btn_Delete/Disabled"]={"visible":not chosen}
	spec["Menu_Button/Btn_Edit"]={"activate":Callable(self,"_rename")}
	spec["Btn_Edit/Normal"]={"visible":chosen}
	spec["Btn_Edit/Disabled"]={"visible":not chosen}
	return spec

func _fill(root: Node2D, out: Dictionary) -> Dictionary:
	var marks: Array=_travel().marks()
	var moving: bool=not source.is_empty()
	var editing: bool=_destination>=0
	if editing:
		# Preview a single move on a detached snapshot. Never mutate a live mark.
		marks.insert(_destination,marks.pop_at(selected))
		var cancel: Dictionary=_locate(root,out,"Btn_Cancel")
		if not cancel.ok:return cancel
		# The authored wide cancel button is centered for standalone use.
		# Reserve the width of the adjacent save button for its touch area.
		cancel.player.source_nodes[cancel.offset].position.x-=_node_size(out,"Menu_Button/Btn_Save").x*0.5
	var rows: Array=[]
	for i: int in range(marks.size()):
		var mark: Dictionary=marks[i]
		var name: String=str(mark.get("name",""))
		var on: bool=i==(_destination if editing else selected)
		rows.append({"member":ROW,"spec":{
			"Panel/Btn_Normal":{"visible":not on,"activate":Callable(self,"_select").bind(i)},
			"Panel/Btn_Pressed":{"visible":on and not editing,"activate":Callable(self,"_select").bind(i)},
			"Panel/Btn_Move":{"visible":true,"activate":Callable(self,"_select").bind(i)} if editing and on else {"exclude":true},
			"Btn_Move/Label":{"role":"source_text","text":name,"visible":true},
			"Btn_Normal/Label":{"role":"source_text","text":name},
			"Btn_Pressed/Label":{"role":"source_text","text":name},
			"Panel/Label_Name":{"role":"source_text","text":_region(mark)}}})
	var placed: Dictionary=_fill_list(root,out,"ListView",rows)
	if not placed.get("ok",false):return placed
	_row_places=range(rows.size()).map(func(i: int) -> Array:return [placed.scenes[i],placed.outs[i]])
	if editing:
		_row_buttons.clear()
		for i: int in range(rows.size()):
			var path: String="Panel/Btn_Move" if i==_destination else "Panel/Btn_Normal"
			var face: Dictionary=_locate(placed.scenes[i],placed.outs[i],path)
			if not face.ok:return face
			_row_buttons.append(face.player.source_nodes[face.offset].get_meta("source_button"))
		_row_buttons[_destination].set_meta(Router.DRAG_META,Callable(self,"_order_input"))
	return {"ok":true,"marks":rows.size(),"moving":moving,"selected":selected}

## --- Actions -----------------------------------------------------------------

func _select(i: int) -> Dictionary:
	if _dragged():return {"ok":true,"ignored_after_drag":true}
	if _destination>=0:
		if i==_destination:return {"ok":true}
		_destination=i
		return _stage()
	if selected==i and not source.is_empty():return _move(i)
	var previous: int=selected
	selected=-1 if selected==i else i
	for row: int in [previous,i]:_show_chosen(row)
	for name: String in ["Btn_Delete","Btn_Edit"]:
		for face: Array in [["Normal",selected>=0],["Disabled",selected<0]]:_visible(_locate(_scene,_out,name+"/"+face[0]),face[1])
	last_result.filled.selected=selected
	return {"ok":true,"handled":true,"selected":selected}

## A press changes the two rows' faces and the two buttons, nothing else.
func _show_chosen(row: int) -> void:
	if row<0 or row>=_row_places.size():return
	for face: Array in [["Panel/Btn_Normal",row!=selected],["Panel/Btn_Pressed",row==selected]]:_visible(_locate(_row_places[row][0],_row_places[row][1],face[0]),face[1])

static func _visible(located: Dictionary, value: bool) -> void:
	if located.get("ok",false):located.player.set_bound_visible(located.offset,value)

## A remembered place: the existing quote behind the HUD confirmation, then
## growth.travel.travel (its own checks, payment and save).
func _move(i: int) -> Dictionary:
	if _dragged():return {"ok":true,"ignored_after_drag":true}
	var travel: Object=_travel()
	var revision: int=_revision()
	var offer: Dictionary=travel.quote(i,source,origin,revision)
	if not offer.get("ok",false):
		_message(str(offer.get("message","이동할 수 없습니다")))
		return {"ok":false}
	var owner: Object=hud()
	if owner==null or not owner.has_method("confirm_action"):return _fail("source_memory_window_confirmation_unavailable")
	var request: Dictionary=source.duplicate(true)
	var from: String=origin
	FeatureReview.request(owner,"기억 장소",str(offer.message),"이동",func(_count: int) -> void:
		var done: Dictionary=travel.travel(i,request,from,revision)
		_message(str(done.get("message","")))
		if done.get("ok",false):_close_requested()
		elif is_open():_stage())
	return {"ok":true,"quoted":"travel"}

func _forget() -> Dictionary:
	var travel: Object=_travel()
	var marks: Array=travel.marks()
	if selected<0 or selected>=marks.size():
		_message("삭제할 기억 장소를 선택하세요")
		return {"ok":false}
	var owner: Object=hud()
	if owner==null or not owner.has_method("confirm_action"):return _fail("source_memory_window_confirmation_unavailable")
	var index: int=selected
	var revision: int=_revision()
	FeatureReview.request(owner,"기억 장소 삭제",str(marks[index].get("name",""))+"\n"+FORGET_TEXT,"삭제",func(_count: int) -> void:
		var done: Dictionary=travel.forget(index,revision)
		_message(str(done.get("message","")))
		if done.get("ok",false):selected=-1
		if is_open():_stage())
	return {"ok":true,"quoted":"forget"}

## Only the move face owns a reorder gesture. Other rows still scroll the
## list, so an off-screen destination can be tapped after scrolling.
func _order_input(event: InputEvent) -> void:
	if not event is InputEventScreenTouch or event.canceled:return
	if event.pressed:
		_drag_start=event.position
		return
	if _drag_start.distance_to(event.position)<=Router.DRAG_SLOP:return
	for i: int in range(_row_buttons.size()):
		if _row_buttons[i]._hit_viewport(event.position):
			_destination=i
			_stage()
			return

func _cancel_order() -> Dictionary:
	_reset_order()
	return _stage()

func _save_order() -> Dictionary:
	if _destination<0 or selected==_destination:return _cancel_order()
	var result: Dictionary=_travel().reorder(selected,_destination,_order_revision)
	_message(str(result.message))
	if result.ok:
		selected=_destination
		_reset_order()
	if result.ok or _order_revision!=_revision():_stage()
	return result

## Keep add-by-name when unselected, and the existing scroll/spell route.
func _edit() -> Dictionary:
	var travel: Object=_travel()
	var count: int=travel.marks().size()
	if source.is_empty() and selected>=0 and selected<count and count>1:
		_destination=selected
		_order_revision=_revision()
		return _stage()
	if source.is_empty() and ask_remember(hud(),travel,func() -> void:
			if is_open():_stage()):return {"ok":true,"asked":"remember"}
	var request: Dictionary=source.duplicate(true)
	close()
	travel.open_native(request)
	return {"ok":true,"routed":"open_native"}

## "현재 장소를 기억하겠습니까?" with the name to keep it under (an empty name
## takes growth.travel's own number). False: this pack has no input box.
static func ask_remember(owner: Node, travel: Object, remembered: Callable=Callable()) -> bool:
	var refusal: String=travel.remember_refusal()
	if not refusal.is_empty():
		owner.show_message(refusal)
		return true
	var revision: int=int(travel.runtime.state.get("revision",0))
	return NameInput.open(owner,REMEMBER_TITLE,"",int(travel.POLICY.name_limit),func(text: String) -> void:
		var done: Dictionary=travel.remember(text,revision)
		owner.show_message(str(done.get("message","")))
		if done.get("ok",false) and remembered.is_valid():remembered.call())!=null

func _rename() -> Dictionary:
	var travel: Object=_travel()
	if selected<0 or travel==null or selected>=(travel.marks() as Array).size():
		_message("이름을 바꿀 기억 장소를 선택하세요")
		return {"ok":false}
	var index: int=selected
	var revision: int=_revision()
	if NameInput.open(hud(),RENAME_TITLE,str(travel.marks()[index].get("name","")),int(travel.POLICY.get("name_limit",0)),func(text: String) -> void:
			var done: Dictionary=travel.rename(index,text,revision)
			_message(str(done.get("message","")))
			if done.get("ok",false) and is_open():_stage())!=null:return {"ok":true,"asked":"rename"}
	var request: Dictionary=source.duplicate(true)
	request["rename_index"]=index
	close()
	travel.open_native(request)
	return {"ok":true,"routed":"open_native","rename_index":index}
