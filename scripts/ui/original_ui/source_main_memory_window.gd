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
##   opens the existing 기억 장소 page, which remembers the current position
##   under a typed name; the count shows n/limit.
## - 이름 변경 opens that page on the selected mark with its name to edit
##   (growth.travel.rename: the remember() name rule, validated save).
## Left empty (no TWILIGHT feature): 혈맹 기억장소 (tab and Btn_ClanMemory),
## 공유, the slot extension row and random teleport row.
const ROOT="UI/FloatingUi/Memory_All.csb"
const ROW="UI/FloatingUi/Memory_List.csb"
var source: Dictionary={}
var origin: String=""
var selected: int=-1
var _destination: int=-1
var _order_revision: int=-1
var _row_buttons: Array[Node]=[]
var _drag_start: Vector2

func _reset_order() -> void:
	_destination=-1
	_order_revision=-1
	_row_buttons.clear()

func close() -> void:
	_reset_order()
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

func _region(mark: Dictionary) -> String:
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
	spec["Nd_Notice/Text_Info"]={"role":"source_text","text":"편집에서 현재 위치를\n기억할 수 있습니다."}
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
	selected=-1 if selected==i else i
	return _stage()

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
	FeatureReview.request(owner,"기억 장소 삭제",str(marks[index].get("name","")),"삭제",func(_count: int) -> void:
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
	var request: Dictionary=source.duplicate(true)
	close()
	travel.open_native(request)
	return {"ok":true,"routed":"open_native"}

func _rename() -> Dictionary:
	var travel: Object=_travel()
	if selected<0 or travel==null or selected>=(travel.marks() as Array).size():
		_message("이름을 바꿀 기억 장소를 선택하세요")
		return {"ok":false}
	var request: Dictionary=source.duplicate(true)
	request["rename_index"]=selected
	close()
	travel.open_native(request)
	return {"ok":true,"routed":"open_native","rename_index":request.rename_index}
