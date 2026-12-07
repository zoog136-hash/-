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
## The quantity row's title and count line name the chosen reward.
## Left empty (no TWILIGHT feature): the quantity buttons (+1 / +10 / Max /
## 직접입력 / 초기화: TWILIGHT opens one box at a time), the calculator and the
## LuckyBag layouts.
const Choices=preload("res://scripts/ui/patch523_reward_choice.gd")
const ROOT="UI/RewardSelectBoxScene.csb"
const BOX="UI/CommonUi/Common_Reward_SelectBox.csb"
const SLOT="UI/CommonUi/Common_Slot.csb"
const P="Common_Reward_SelectBox_Layout/Nd_Reward_SelectBox/"
## Common_Slot nodes left out (badges and states no rule here sets).
const SLOT_EXCLUDED: Array[String]=["Nd_Grace","Nd_Properties","Nd_Properties_Smelt","Nd_Lock","Nd_Wrong","Sp_Center","Sp_Left_Top","Sp_Left_Middle","Sp_Right_Top","Sp_Left_Bottom","Label_Center","Sp_Random","Sp_Choice","Sp_Infinity","Sp_Check","Img_Enchant","Sp_Pause","Btn_Probability","Btn_Detail","Nd_Collected"]
const BLESSING={2:"축복받은 ",3:"저주받은 "}
var chosen: int=-1
var _dialog: WeakRef
var _rows: Array=[]
## The mounted rows' Sp_Select nodes ([player, offset] per row): a tap only
## moves the selection mark, renames the chosen reward and enables 보상 받기
## in place instead of building the window again (a 40-row card box).
var _marks: Array=[]
var _row_buttons: Array=[]
var _labels: Array=[]
var _group_count: int=0
## Mounted reward slots' picture nodes (row order) and the name tag shown right above the chosen
## one (user 523.1260: "상자 선택시 선택 아이템 바로 위에 이름").
var _slot_scenes: Array=[]
var _name_tag: Node2D
var _count_label: Dictionary={}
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
	_dialog=weakref(dialog)
	_rows=dialog.original_rows()
	if _rows.is_empty():return _fail("source_reward_select_rows_empty")
	_group_count=dialog.selection_group_count() if dialog.has_method("selection_group_count") else 0
	chosen=-1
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

## --- Spec -----------------------------------------------------------------------

func _spec() -> Dictionary:
	var spec: Dictionary={}
	spec["Common_Reward_SelectBox_Layout"]={"visible":true}
	for name: String in ["Common_Reward_SelectBox_LuckyBag01_Layout","Common_Reward_SelectBox_LuckyBag02_Layout"]:spec[name]={"exclude":true}
	spec["Black_BG"]={"role":"consume"}
	spec["Common_Reward_SelectBox_Layout/Nd_Common_Calculator"]={"exclude":true}
	# The quantity row's buttons have no TWILIGHT feature; its title and
	# count line name the chosen reward (TWILIGHT 근사).
	for name: String in ["Btn_1","Btn_10","Btn_Max","Btn_Self","Btn_Reset"]:spec[P+"Nd_Amount/"+name]={"exclude":true}
	var owner: Object=dialog()
	var hint: String=owner.selection_hint() if owner!=null and owner.has_method("selection_hint") else ""
	spec[P+"Nd_Amount/Label_SubTitle"]={"role":"source_text","text":"선택한 보상" if hint.is_empty() else hint}
	spec[P+"Nd_Amount/Label_Num"]={"role":"source_text","text":reward_name(_rows[chosen]) if chosen>=0 and chosen<_rows.size() else "받을 보상을 고르세요"}
	for fx: String in ["Fx_Popup_LeftUp","Fx_Popup_RightBottom"]:spec[P+fx]={"exclude":true}
	var box: Dictionary=owner.box_info() if owner!=null and owner.has_method("box_info") else {}
	var title: String=str(box.get("name",""))
	spec[P+"Bg/Label_Title"]={"role":"source_text","text":title if not title.is_empty() else "선택 보상"}
	spec[P+"Bg/Label_Num"]={"role":"source_text","text":_count_text(),"visible":true} if _group_count>1 else {"visible":false}
	_slot_spec(spec,P+"Nd_Slot/Common_Slot/")
	spec[P+"Nd_Slot/Common_Slot/Sp_Select"]={"visible":false}
	spec[P+"Nd_Slot/Common_Slot/Text_Amount"]={"visible":false}
	spec[P+"Nd_Slot/Common_Slot/Btn"]={"activate":_open_item_info.bind(int(box.get("item_class_id",0))),"displaystate":int(box.get("item_class_id",0))>0}
	var ready: bool=_ready_to_claim()
	spec[P+"Btn_OK"]={"activate":Callable(self,"_confirm"),"displaystate":ready}
	spec[P+"Btn_OK/Normal"]={"visible":ready}
	spec[P+"Btn_OK/Disabled"]={"visible":not ready}
	for state: String in ["Normal","Disabled"]:spec[P+"Btn_OK/%s/Label" % state]={"role":"source_text","text":"보상 받기"}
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
	_slot_scenes=[]
	_name_tag=null
	_count_label={}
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
		spec["Text_Amount"]={"role":"source_text","text":_number(int(row.get("amount",1))),"visible":int(row.get("amount",1))>1}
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
		# The slot's own frame (Sp_IconSample: the picture area the
		# selection frame surrounds) places the chosen reward's name.
		_slot_scenes.append(located.player.source_nodes.get(located.offset) if located.get("ok",false) else null)
	for suffix: String in [P+"Nd_Amount/Label_Num",P+"Btn_OK",P+"Btn_OK/Normal",P+"Btn_OK/Disabled"]:
		var found: Dictionary=_locate(root,out,suffix)
		_labels.append([found.player,int(found.offset)] if found.get("ok",false) else [])
	if _group_count>1:_count_label=_locate(root,out,P+"Bg/Label_Num")
	_show_name_tag(root,out)
	return {"ok":true,"rows":rows.size(),"chosen":chosen,"pictures":pictures}

## The chosen reward's name, right above its slot in the list: the same
## original font, size and colour as the window's own reward line
## (Nd_Amount/Label_Num), centred on the slot and kept inside the list's
## width at the row edges. The list clips its rows to its own area, so the
## tag hangs on the window itself (above the clip) and follows the slot when
## the list scrolls; it moves with every new choice and is hidden while its
## slot is scrolled out of view.
const NAME_TAG_GAP: float=1.0
func _show_name_tag(root: Node2D=_scene, out: Dictionary=_out) -> bool:
	if is_instance_valid(_name_tag):
		if _name_tag.get_parent()!=null:_name_tag.get_parent().remove_child(_name_tag)
		_name_tag.queue_free()
	_name_tag=null
	if chosen<0 or chosen>=_rows.size() or chosen>=_slot_scenes.size() or not is_instance_valid(root):return false
	var bounds: Rect2=slot_rect(_slot_scenes[chosen],root)
	var located: Dictionary=_locate(root,out,P+"ListView")
	var area: Rect2=slot_rect(located.player.source_nodes.get(located.offset),root) if located.get("ok",false) else Rect2()
	if bounds.size==Vector2.ZERO or area.size==Vector2.ZERO:return false
	var source: Dictionary=_locate(root,out,P+"Nd_Amount/Label_Num")
	var source_node: Node=source.player.source_nodes.get(source.offset) if source.get("ok",false) else null
	var line: Variant=source_node.get_meta("source_text") if is_instance_valid(source_node) and source_node.has_meta("source_text") else null
	if not is_instance_valid(line) or line.get("original_font")==null:return false
	var font: FontFile=line.original_font
	var options: Dictionary=(line.original_options as Dictionary).duplicate(true)
	var text: String=reward_name(_rows[chosen])
	var font_size: int=int(options.get("fontSize",16))
	var width: float=ceilf(font.get_string_size(line.shown_text(text),HORIZONTAL_ALIGNMENT_LEFT,-1,font_size).x)+4.0
	var height: float=ceilf(font.get_height(font_size))
	options.text=text
	options["hAlignment"]=1
	options["vAlignment"]=1
	options["_cocos_wrap"]=false
	options["isCustomSize"]=false
	var tag: Node2D=preload("res://scripts/ui/original_ui/source_text.gd").new()
	tag.name="ChosenRewardName"
	if not tag.configure(font,options,Vector2(width,height)).get("ok",false):
		tag.free()
		return false
	tag.modulate=line.modulate
	var x: float=bounds.get_center().x-width*0.5
	x=clampf(x,area.position.x,area.end.x-width) if width<=area.size.x else area.get_center().x-width*0.5
	tag.position=Vector2(x,bounds.position.y-NAME_TAG_GAP)
	tag.z_index=10
	# Only while the top of the chosen slot shows in the list's area (a
	# lower row the list cuts off still shows its name over its top edge).
	tag.visible=bounds.position.y>=area.position.y-1.0 and bounds.position.y<area.end.y
	root.add_child(tag)
	_name_tag=tag
	return true

func _scrolled(_key: String) -> void:
	if is_instance_valid(_name_tag):_show_name_tag()

## The authored rectangle of a source node (its SourceContentOrigin and
## size) in `space` (y down), through the local transforms up to `space`:
## the window may still be staged outside the tree while it is filled.
static func slot_rect(node: Variant, space: Node) -> Rect2:
	if not node is Node2D or not is_instance_valid(node) or space==null:return Rect2()
	var origin: Node2D=(node as Node2D).get_node_or_null("SourceContentOrigin")
	var extent: Variant=(node as Node2D).get_meta("source_size",[0,0])
	if origin==null or not extent is Array or (extent as Array).size()<2:return Rect2()
	var to_space: Transform2D=Transform2D.IDENTITY
	var at: Node=origin
	while at!=space:
		if not at is CanvasItem:return Rect2()
		to_space=(at as CanvasItem).get_transform()*to_space
		at=at.get_parent()
	var a: Vector2=to_space*Vector2(0,-float(extent[1]))
	var b: Vector2=to_space*Vector2(float(extent[0]),0)
	return Rect2(a,Vector2.ZERO).expand(b)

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
	_message(reward_name(_rows[index]))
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
	ok=ok and _labels[1][0].set_bound_displaystate(_labels[1][1],ready).get("ok",false)
	ok=ok and _labels[2][0].set_bound_visible(_labels[2][1],ready).get("ok",false)
	ok=ok and _labels[3][0].set_bound_visible(_labels[3][1],not ready).get("ok",false)
	if ok:_show_name_tag()
	return ok

## 보상 받기: the dialog's own claim of the chosen row.
func _confirm() -> Dictionary:
	var owner: Object=dialog()
	if not _ready_to_claim():
		_message("그룹마다 하나씩 고르세요" if _group_count>1 else "받을 보상을 고르세요")
		return {"ok":false}
	if owner==null:
		close()
		return _fail("source_reward_select_dialog_unavailable")
	var claimed: bool=owner.claim_grouped_entities() if _group_count>1 else bool(owner.claim_entity(int(_rows[chosen].entity_id)))
	if claimed:close()
	return {"ok":claimed,"claimed":claimed}

## 취소: the box stays; the dialog and this window close.
func _cancel() -> Dictionary:
	var owner: Object=dialog()
	close()
	if owner is Node and is_instance_valid(owner):(owner as Node).queue_free()
	return {"ok":true,"cancelled":true}

func _close_requested() -> Dictionary:
	return _cancel()
