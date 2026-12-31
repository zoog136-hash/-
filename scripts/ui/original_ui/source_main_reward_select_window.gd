extends "res://scripts/ui/original_ui/source_main_window_kit.gd"
## The original 523 선택 보상 window (RewardSelectBoxScene /
## Common_Reward_SelectBox) over the existing reward choice
## (scripts/ui/patch523_reward_choice.gd: the box's original rows, the class
## filter, the claim and its save). The dialog opens this window and stays,
## hidden, as the owner its callers know; 확인 claims the chosen row through
## dialog.claim_entity, 취소 closes both (the box is kept).
## - Nd_Slot: the box's own original item picture; ListView: one Common_Slot
##   per reward (original picture, ×amount, Sp_Select on the chosen one),
##   a tap chooses it and names it (+N, 축복/저주).
## The quantity row's title and count line name the chosen reward: the
## original's own orange line (Nd_Amount/Label_Num) is the only place the
## chosen name is drawn (user 523.1316: no second copy above the slot row).
## Before a choice that line is the client's own "보유 수량 : N". Nd_Amount's
## +1 / +10 / Max / 직접입력 / 초기화 set how many boxes 모두 확인 (N) opens with
## the chosen reward; a single box shows them in their disabled look. 직접입력
## is the shared keypad (try_open_quantity, the same Common_Calculator).
## Left out: the LuckyBag layouts.
const Choices=preload("res://scripts/ui/patch523_reward_choice.gd")
const GradeFx=preload("res://scripts/ui/original_ui/source_main_card_grade_fx.gd")
const IDENTITY=preload("res://scripts/ui/source523_item_identity.gd")
const ROOT="UI/RewardSelectBoxScene.csb"
const BOX="UI/CommonUi/Common_Reward_SelectBox.csb"
const SLOT="UI/CommonUi/Common_Slot.csb"
const P="Common_Reward_SelectBox_Layout/Nd_Reward_SelectBox/"
## Common_Slot nodes left out (badges and states no rule here sets).
const SLOT_EXCLUDED: Array[String]=["Nd_Grace","Nd_Properties","Nd_Properties_Smelt","Nd_Lock","Nd_Wrong","Sp_Center","Sp_Left_Top","Sp_Left_Middle","Sp_Right_Top","Sp_Left_Bottom","Label_Center","Sp_Random","Sp_Choice","Sp_Infinity","Sp_Check","Img_Enchant","Sp_Pause","Btn_Probability","Btn_Detail","Nd_Collected"]
const BLESSING={2:"축복받은 ",3:"저주받은 "}
## Nd_Amount button -> boxes added (Max, 직접입력 and 초기화 are not steps).
const AMOUNT_STEPS: Dictionary={"Btn_1":1,"Btn_10":10,"Btn_Max":0,"Btn_Self":0,"Btn_Reset":0}
var chosen: int=-1
## Boxes to open with the chosen reward.
var count: int=1
var _dialog: WeakRef
var _rows: Array=[]
## The mounted rows' Sp_Select nodes ([player, offset] per row): a tap only
## moves the selection mark, renames the chosen reward and enables 보상 받기
## in place instead of building the window again (a 40-row card box).
var _marks: Array=[]
var _row_buttons: Array=[]
var _labels: Array=[]
var _group_count: int=0
var _count_label: Dictionary={}
var _ok_labels: Array=[]
## Full builds of the window (tests).
var builds: int=0

func required_members() -> Array[String]:
	return [ROOT,BOX,SLOT]

func _root_member() -> String:
	return ROOT

## RewardSelectBoxScene is laid out on the 1200x675 design frame.
func _root_position() -> Vector2:
	return Vector2.ZERO

func open(parent: Node, dialog: Object) -> Dictionary:
	if not is_instance_valid(dialog) or not dialog.has_method("original_rows") or not dialog.has_method("claim_entity"):return _fail("source_reward_select_dialog_unavailable")
	var rows: Array=dialog.original_rows()
	if rows.is_empty():return _fail("source_reward_select_rows_empty")
	# CashPackages._choose can replace an owner without closing this window.
	# Disconnect and dispose that owner before rebinding: its deferred tree
	# exit would otherwise close the new selector. Reopening the same owner
	# keeps that owner alive.
	if self.dialog()!=dialog:close()
	_dialog=weakref(dialog)
	_rows=rows
	_group_count=dialog.selection_group_count() if dialog.has_method("selection_group_count") else 0
	chosen=-1
	count=1
	if dialog is Node and not (dialog as Node).tree_exiting.is_connected(close):(dialog as Node).tree_exiting.connect(close)
	return open_window(parent)

func input_scene() -> Node2D:
	return _scene if is_open() else null

func append_row_buttons(found: Array) -> void:
	# Common_Slot controls are intentionally skipped by the ordinary bag
	# router. Here these exact buttons are owned by the displayed chooser.
	for button: Variant in _row_buttons:
		if is_instance_valid(button) and not found.has(button):found.append(button)

func dialog() -> Object:
	return _dialog.get_ref() if _dialog!=null else null

static func reward_name(row: Dictionary) -> String:
	var enchant: int=int(row.get("enchant",0))
	return "%s%s%s ×%d" % ["+%d " % enchant if enchant>0 else "",str(BLESSING.get(int(row.get("blessing",0)),"")),str(row.get("name","")),int(row.get("amount",1))]

## The slot's one number: an amount, or a single item's +N as in the bag.
static func slot_number(row: Dictionary) -> String:
	var amount: int=int(row.get("amount",1))
	if amount>1:return _number(amount)
	return "+%d" % int(row.enchant) if int(row.get("enchant",0))>0 else ""

## --- Spec -----------------------------------------------------------------------

func _spec() -> Dictionary:
	var spec: Dictionary={}
	spec["Common_Reward_SelectBox_Layout"]={"visible":true}
	for name: String in ["Common_Reward_SelectBox_LuckyBag01_Layout","Common_Reward_SelectBox_LuckyBag02_Layout"]:spec[name]={"exclude":true}
	spec["Black_BG"]={"role":"consume"}
	spec["Common_Reward_SelectBox_Layout/Nd_Common_Calculator"]={"exclude":true}
	var several: bool=_maximum()>1
	for name: String in AMOUNT_STEPS:
		spec[P+"Nd_Amount/"+name]={"activate":Callable(self,"_amount_tapped").bind(name),"displaystate":several}
		spec[P+"Nd_Amount/"+name+"/Normal"]={"visible":several}
		spec[P+"Nd_Amount/"+name+"/Disabled"]={"visible":not several}
	var owner: Object=dialog()
	var hint: String=owner.selection_hint() if owner!=null and owner.has_method("selection_hint") else ""
	spec[P+"Nd_Amount/Label_SubTitle"]={"role":"source_text","text":"아이템 수량 선택" if hint.is_empty() else hint}
	var picked: bool=chosen>=0 and chosen<_rows.size()
	spec[P+"Nd_Amount/Label_Num"]=GradeFx.name_spec(_grade_of(_rows[chosen]) if picked else {},reward_name(_rows[chosen]) if picked else "보유 수량 : %d" % _owned())
	for fx: String in ["Fx_Popup_LeftUp","Fx_Popup_RightBottom"]:spec[P+fx]={"exclude":true}
	var box: Dictionary=owner.box_info() if owner!=null and owner.has_method("box_info") else {}
	# The opened box's name stays the title (user 523.1335, box_open_name_main_test);
	# without one, the client's own text of this title.
	var title: String=str(box.get("name",""))
	spec[P+"Bg/Label_Title"]={"role":"source_text","text":title if not title.is_empty() else "원하는 보상을 선택해 주세요."}
	spec[P+"Bg/Label_Num"]={"role":"source_text","text":_count_text(),"visible":true} if _group_count>1 else {"visible":false}
	_slot_spec(spec,P+"Nd_Slot/Common_Slot/")
	spec[P+"Nd_Slot/Common_Slot/Sp_Select"]={"visible":false}
	spec[P+"Nd_Slot/Common_Slot/Text_Amount"]={"visible":false}
	spec[P+"Nd_Slot/Common_Slot/Btn"]={"activate":_open_item_info.bind(int(box.get("item_class_id",0))),"displaystate":int(box.get("item_class_id",0))>0}
	var ready: bool=_ready_to_claim()
	spec[P+"Btn_OK"]={"activate":Callable(self,"_confirm"),"displaystate":ready}
	spec[P+"Btn_OK/Normal"]={"visible":ready}
	spec[P+"Btn_OK/Disabled"]={"visible":not ready}
	for state: String in ["Normal","Disabled"]:spec[P+"Btn_OK/%s/Label" % state]={"role":"source_text","text":_ok_text()}
	spec[P+"Btn_Cancel"]={"activate":Callable(self,"_cancel")}
	return spec

func _slot_spec(spec: Dictionary, p: String) -> void:
	spec[p+"Sp_IconSample"]={"role":"source_asset_slot","visible":false}
	for name: String in SLOT_EXCLUDED:spec[p+name]={"exclude":true}

## --- Fill -----------------------------------------------------------------------

func _fill(root: Node2D, out: Dictionary) -> Dictionary:
	builds+=1
	_marks=[]
	_row_buttons=[]
	_labels=[]
	_count_label={}
	_ok_labels=[]
	var pictures: int=0
	var owner: Object=dialog()
	var box: Dictionary=owner.box_info() if owner!=null and owner.has_method("box_info") else {}
	var icon: Dictionary=_locate(root,out,"Nd_Slot/Common_Slot/Sp_IconSample")
	if icon.get("ok",false) and _show_item_icon(icon.player,icon.offset,_item_picture(int(box.get("item_class_id",0)),str(box.get("name","")))):pictures+=1
	var rows: Array=[]
	for index: int in range(_rows.size()):
		var row: Dictionary=_rows[index]
		var spec: Dictionary={}
		_slot_spec(spec,"")
		spec["Sp_Select"]={"visible":_marked(index)}
		var number: String=slot_number(row)
		spec["Text_Amount"]={"role":"source_text","text":number,"visible":not number.is_empty()}
		spec["Btn"]={"activate":Callable(self,"_choose").bind(index)}
		rows.append({"member":SLOT,"spec":spec})
	var placed: Dictionary=_fill_list(root,out,P+"ListView",rows,NAN,false,5)
	if not placed.get("ok",false):return placed
	for index: int in range(rows.size()):
		var action: Dictionary=_locate(placed.scenes[index],placed.outs[index],"Btn")
		var action_node: Node=action.player.source_nodes.get(action.offset) if action.get("ok",false) else null
		_row_buttons.append(action_node.get_meta("source_button",null) if is_instance_valid(action_node) and action_node.has_meta("source_button") else null)
		var located: Dictionary=_locate(placed.scenes[index],placed.outs[index],"Sp_IconSample")
		var row: Dictionary=_rows[index]
		if located.get("ok",false) and _show_item_icon(located.player,located.offset,_item_picture(int(row.get("item_class_id",0)),str(row.get("name","")))):pictures+=1
		var mark: Dictionary=_locate(placed.scenes[index],placed.outs[index],"Sp_Select")
		_marks.append([mark.player,int(mark.offset)] if mark.get("ok",false) else [])
	for suffix: String in [P+"Nd_Amount/Label_Num",P+"Btn_OK",P+"Btn_OK/Normal",P+"Btn_OK/Disabled"]:
		var found: Dictionary=_locate(root,out,suffix)
		_labels.append([found.player,int(found.offset)] if found.get("ok",false) else [])
	for state: String in ["Normal","Disabled"]:_ok_labels.append(_locate(root,out,P+"Btn_OK/%s/Label" % state))
	if _group_count>1:_count_label=_locate(root,out,P+"Bg/Label_Num")
	return {"ok":true,"rows":rows.size(),"chosen":chosen,"pictures":pictures}

static func _item_picture(item_class_id: int, title: String) -> Dictionary:
	if item_class_id<=0:return {"ok":false}
	return Choices.describe_choice_icon(item_class_id,title)

## --- Actions --------------------------------------------------------------------

func _choose(index: int) -> Dictionary:
	if _dragged():return {"ok":true,"ignored_after_drag":true}
	if index<0 or index>=_rows.size():return {"ok":false}
	chosen=index
	var owner: Object=dialog()
	if _group_count>1 and owner!=null:owner.pick_grouped_entity(int(_rows[index].entity_id))
	# No system message here: the window's own Nd_Amount/Label_Num names the
	# choice. The HUD notice (MessBoxHUDBot) lay over 취소/보상 받기 (user
	# 523.1335); the original has no notice for a row tap.
	if _mark_in_place():return {"ok":true,"handled":true,"in_place":true,"chosen":chosen}
	return _stage()

func _selected_groups() -> Array:
	var owner: Object=dialog()
	return owner.selected_group_entities() if _group_count>1 and owner!=null else []

func _marked(index: int) -> bool:
	return int(_rows[index].entity_id) in _selected_groups() if _group_count>1 else index==chosen

func _count_text() -> String:
	return "%d/%d" % [_selected_groups().size(),_group_count]

func _ready_to_claim() -> bool:
	return _selected_groups().size()==_group_count if _group_count>1 else chosen>=0 and chosen<_rows.size()

func _maximum() -> int:
	var owner: Object=dialog()
	return owner.maximum_openings() if owner!=null and owner.has_method("maximum_openings") else 1

## Boxes owned; a box opened one at a time may be owned in greater number.
func _owned() -> int:
	var owner: Object=dialog()
	return owner.owned_boxes() if owner!=null and owner.has_method("owned_boxes") else _maximum()

func _ok_text() -> String:
	return "모두 확인 (%d)" % count

func _amount_tapped(name: String) -> Dictionary:
	var maximum: int=_maximum()
	if maximum<=1:return {"ok":true,"count":count}
	if name=="Btn_Self":
		var hud: Object=_hud.get_ref() if _hud!=null else null
		var controller: Variant=hud.get("original_main_ui_controller") if hud!=null else null
		if not is_instance_valid(controller) or not controller.has_method("try_open_quantity"):return _fail("source_reward_select_keypad_unavailable")
		return controller.try_open_quantity(maximum,_set_count)
	return _set_count(maximum if name=="Btn_Max" else 1 if name=="Btn_Reset" else count+int(AMOUNT_STEPS[name]))

func _set_count(value: int) -> Dictionary:
	count=clampi(value,1,_maximum())
	for label: Dictionary in _ok_labels:
		if label.get("ok",false) and is_instance_valid(label.player):label.player.set_bound_text(label.offset,_ok_text())
	return {"ok":true,"count":count}

## Moves the selection to `chosen` in the mounted window; false when it has
## to be built again (not open, or a node is missing).
func _mark_in_place() -> bool:
	if not is_open() or _marks.size()!=_rows.size() or _labels.size()!=4:return false
	for entry: Array in _marks+_labels:
		if entry.is_empty() or not is_instance_valid(entry[0]):return false
	for index: int in range(_marks.size()):
		if not _marks[index][0].set_bound_visible(_marks[index][1],_marked(index)).get("ok",false):return false
	if _count_label.get("ok",false):_count_label.player.set_bound_text(_count_label.offset,_count_text())
	var ready: bool=_ready_to_claim()
	var ok: bool=_labels[0][0].set_bound_text(_labels[0][1],reward_name(_rows[chosen])).get("ok",false)
	_labels[0][0].set_bound_color(_labels[0][1],GradeFx.name_rgb(_grade_of(_rows[chosen])))
	ok=ok and _labels[1][0].set_bound_displaystate(_labels[1][1],ready).get("ok",false)
	ok=ok and _labels[2][0].set_bound_visible(_labels[2][1],ready).get("ok",false)
	ok=ok and _labels[3][0].set_bound_visible(_labels[3][1],not ready).get("ok",false)
	return ok

## 보상 받기: the dialog's own claim of the chosen row.
func _confirm() -> Dictionary:
	var owner: Object=dialog()
	if not _ready_to_claim():
		_message("그룹마다 하나씩 고르세요" if _group_count>1 else "원하는 보상을 선택해 주세요.")
		return {"ok":false}
	if owner==null:
		close()
		return _fail("source_reward_select_dialog_unavailable")
	var claimed: bool=owner.claim_grouped_entities() if _group_count>1 else bool(owner.claim_entity(int(_rows[chosen].entity_id),count) if owner.has_method("maximum_openings") else owner.claim_entity(int(_rows[chosen].entity_id)))
	if claimed:close()
	return {"ok":claimed,"claimed":claimed}

## 취소: the box stays; the dialog and this window close.
func _cancel() -> Dictionary:
	close()
	return {"ok":true,"cancelled":true}

func _close_requested() -> Dictionary:
	return _cancel()

## Closed from outside (another original window opening runs
## close_feature_windows, or the HUD closing its workspace): the hidden
## fallback dialog this window stood for is cancelled with it, as 취소 does
## (opening never debits). It used to stay alive and hidden, and its HUD meta
## made pointer_transfer cancel every bag / skill window drag
## (reward_choice_blocks_pointer, user 523.1719 "퀵슬롯 드래그 전부 막힘").
func close() -> void:
	var owner: Object=dialog()
	# queue_free defers tree_exiting until end of frame. That old signal
	# must not dismiss a new choice opened on this same window instance.
	if is_instance_valid(owner) and owner is Node and owner.tree_exiting.is_connected(close):
		owner.tree_exiting.disconnect(close)
	_dialog=null
	super.close()
	if owner is Node and is_instance_valid(owner) and not (owner as Node).is_queued_for_deletion():(owner as Node).queue_free()

## The chosen reward's original grade (its ItemClass.GradeID) for its name colour.
static func _grade_of(row: Dictionary) -> Dictionary:
	return {"source_grade_id":IDENTITY.row(int(row.get("item_class_id",0))).get("GradeID")}
