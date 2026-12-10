extends "res://scripts/ui/original_ui/source_main_window_kit.gd"
## The original 523 비법서 제작 window: UI/ComposeScene.csb (Compose_All ->
## Compose_Production + Compose_Inventory), opened by using a ScrollGachaCraft
## 비법서 from the bag (World._on_inventory_item_activated -> HUD
## open_gacha_craft523). Compose_Popup_HelpBox (the window's own help) names
## it: "비법서 제작 시스템 … 희귀 제작 비법서 … 와 신비한 구슬을 소모하여 …".
## Rules, costs, draws and saves stay in patch523_gacha_craft.gd (original
## GachaCraft / GachaCraftGroupProbability / GachaCraftOutput /
## GachaCraftBoundItem / ChangeCost and the book's Bonus 2302-2332 rows).
##  - Nd_Slot/Inventory_Slot0: the used 비법서 (its own bag stack).
##  - Nd_Slot/Inventory_Slot1: the book's material (Bonus 2312 × 2322). A touch
##    registers it from the bag ("제작에 사용할 재료를 선택해주세요."); the
##    five Compose_Slot cells then list one item of each group with its
##    GroupSelectProbability (Label_Probability).
##  - Nd_Item/Btn_Change: redraws the list for GachaCraft.ChangeCost 아데나.
##  - Btn_Production: book + material + GachaCraftCost (Bonus 2332) 아데나;
##    one cell is picked by GroupSelectProbability and the result screen
##    (Compose_Fullscreen, source_main_gacha_craft_result_window) shows it.
## Compose_Inventory's SlotSet names QuickSlotEdit_SlotSet, absent from the 523
## client: the pack scope leaves it (and the unconnected ToolTip) out
## (build_client523_main_ui_pack WHOLE_SCOPES); its 닫기, 재료 tab, bag count and
## 아데나 stay. TWILIGHT 근사: Inventory_Slot1 takes the book's one material
## by a touch instead of the absent material grid.
const ROOT="UI/ComposeScene.csb"
const ALL="UI/Compose/Compose_All.csb"
const PRODUCTION="UI/Compose/Compose_Production.csb"
const INVENTORY="UI/Compose/Compose_Inventory.csb"
const CELL="UI/Compose/Compose_Slot.csb"
const SLOT="UI/CommonUi/Common_Slot.csb"
const HELP="UI/Compose/Compose_Popup_HelpBox.csb"
const GACHA=preload("res://scripts/crafting/patch523_gacha_craft.gd")
const SourceImages=preload("res://scripts/ui/source523_image_assets.gd")
const ResultWindow=preload("res://scripts/ui/original_ui/source_main_gacha_craft_result_window.gd")
const SLOT_EXCLUDED: Array[String]=["Nd_Grace","Nd_Properties","Nd_Properties_Smelt","Nd_Lock","Nd_Wrong","Sp_Select","Sp_Center","Sp_Left_Top","Sp_Left_Middle","Sp_Right_Top","Sp_Left_Bottom","Label_Center","Sp_Random","Sp_Choice","Sp_Infinity","Sp_Check","Img_Enchant","Sp_Pause","Btn_Probability","Btn_Detail","Nd_Collected"]
const CELLS: int=5
const C="Nd_Common/"
var book_id: int=0
var book_uid: String=""
var registered: bool=false
## patch523_gacha_craft.candidates() of the open book (empty until registered).
var listed: Array=[]
var last_message: String=""
var last_craft: Dictionary={}
var result_window: RefCounted
## Why the result screen could not open ({} when it opened).
var result_problem: Dictionary={}
var _help: Node2D
var pictures: int=0

func required_members() -> Array[String]:
	return [ROOT,ALL,PRODUCTION,INVENTORY,CELL,SLOT]

func _root_member() -> String:
	return ROOT

## ComposeScene is a full 1200×675 scene that itself places Compose_All_Layout
## at its centre (600, 337.5): its root stays at the design origin.
func _root_position() -> Vector2:
	return Vector2.ZERO

func open(parent: Node, item_class_id: int, uid: String) -> Dictionary:
	if GACHA.spec(item_class_id).is_empty():return _fail("source_gacha_craft_book_unavailable")
	book_id=item_class_id
	book_uid=uid
	registered=false
	listed=[]
	last_message=""
	last_craft={}
	return open_window(parent)

## The live quote of the open book (owner rules: book, material, 아데나).
func quote() -> Dictionary:
	var owner: Object=world()
	return GACHA.quote(owner,book_id,book_uid) if owner!=null else {"ok":false}

func _spec() -> Dictionary:
	var spec: Dictionary={}
	var item: Dictionary=GACHA.spec(book_id)
	var quoted: Dictionary=quote()
	var owner: Object=world()
	var gold: int=int(owner.gold) if owner!=null else 0
	spec["Nd_Inventory/ScrollView"]={"exclude":true}
	spec["Nd_Inventory/ToolTip"]={"exclude":true}
	spec["Nd_Inventory/Btn_Close"]={"activate":Callable(self,"_close_requested")}
	spec["Nd_Inventory/Tab/Btn_All_On"]={"visible":true}
	spec["Nd_Inventory/Tab/Btn_All_Off"]={"visible":false}
	spec["Nd_Inventory/Nd_Adena/Text_Volume"]={"role":"source_text","text":_number(gold)}
	spec["Nd_Inventory/Nd_Number/Label_Count"]={"role":"source_text","text":_bag_count()}
	spec[C+"Btn_HelpBox"]={"activate":Callable(self,"_toggle_help")}
	for side: String in ["Inventory_Slot0","Inventory_Slot1"]:
		_slot_spec(spec,C+"Nd_Slot/"+side+"/")
	var material: Dictionary=quoted.get("material",{}) if quoted.get("material") is Dictionary else {}
	spec[C+"Nd_Slot/Inventory_Slot0/Text_Amount"]={"role":"source_text","text":_number(int(quoted.get("books_owned",0)))}
	spec[C+"Nd_Slot/Inventory_Slot1/Text_Amount"]={"role":"source_text","text":"%s/%s" % [_number(int(material.get("owned",0))),_number(int(material.get("need",item.get("material_amount",0))))],"visible":registered}
	spec[C+"Nd_Slot/Inventory_Slot1/Btn"]={"activate":Callable(self,"_register_material")}
	spec[C+"Nd_Slot/Icon"]={"visible":not registered}
	spec[C+"Fx_Item_Active_Right"]={"visible":not registered}
	for index: int in CELLS:
		var cell: String=C+"Nd_Item/Compose_Slot_%d/" % index
		var has: bool=index<listed.size()
		_slot_spec(spec,cell+"Common_Slot/")
		spec[cell+"Common_Slot/Text_Amount"]={"role":"source_text","text":_amount_text(listed[index]) if has else " ","visible":has}
		spec[cell+"Common_Slot/Btn"]={"activate":_open_item_info.bind(int(listed[index].item_class_id) if has else 0),"displaystate":has}
		spec[cell+"Label_Probability"]={"role":"source_text","text":GACHA.group_percent_text(int(listed[index].group_weight)) if has else " ","visible":has}
		spec[C+"Nd_Item/Fx_Change_%d" % index]={"visible":false}
	var change_cost: int=int(item.get("change_cost",0))
	var can_change: bool=registered and gold>=change_cost
	spec[C+"Nd_Item/Btn_Change"]={"activate":Callable(self,"_change"),"displaystate":can_change}
	spec[C+"Nd_Item/Btn_Change/Normal"]={"visible":can_change}
	spec[C+"Nd_Item/Btn_Change/Disabled"]={"visible":not can_change}
	spec[C+"Nd_Item/Btn_Change/Text_Price"]={"role":"source_text","text":_number(change_cost)}
	var can_make: bool=registered and not listed.is_empty() and quoted.get("ok",false)
	spec[C+"Btn_Production"]={"activate":Callable(self,"_produce"),"displaystate":can_make}
	spec[C+"Btn_Production/Normal"]={"visible":can_make}
	spec[C+"Btn_Production/Disabled"]={"visible":not can_make}
	spec[C+"Btn_Production/Text_Price"]={"role":"source_text","text":_number(int(quoted.get("gold_cost",item.get("cost",0))))}
	spec[C+"Fx_Btn_Production"]={"visible":false}
	return spec

func _slot_spec(spec: Dictionary, p: String) -> void:
	spec[p+"Sp_IconSample"]={"role":"source_asset_slot","visible":false}
	for name: String in SLOT_EXCLUDED:spec[p+name]={"exclude":true}

func _fill(root: Node2D, out: Dictionary) -> Dictionary:
	pictures=0
	var item: Dictionary=GACHA.spec(book_id)
	if _icon(root,out,C+"Nd_Slot/Inventory_Slot0/Sp_IconSample",book_id,str(item.get("name","")),true):pictures+=1
	if _icon(root,out,C+"Nd_Slot/Inventory_Slot1/Sp_IconSample",int(item.get("material_id",0)),str(item.get("material_name","")),registered):pictures+=1
	for index: int in mini(CELLS,listed.size()):
		if _icon(root,out,C+"Nd_Item/Compose_Slot_%d/Common_Slot/Sp_IconSample" % index,int(listed[index].item_class_id),str(listed[index].name),true):pictures+=1
	return {"ok":true,"pictures":pictures}

func _icon(root: Node2D, out: Dictionary, suffix: String, item_class_id: int, title: String, shown: bool) -> bool:
	if not shown or item_class_id<=0:return false
	var located: Dictionary=_locate(root,out,suffix)
	if not located.get("ok",false):return false
	return _show_item_icon(located.player,located.offset,SourceImages.describe_item_class(item_class_id,title))

static func _amount_text(candidate: Dictionary) -> String:
	var parts: Array[String]=[]
	if int(candidate.get("enchant",0))>0:parts.append("+%d" % int(candidate.enchant))
	if int(candidate.get("amount",1))>1:parts.append(_number(int(candidate.amount)))
	return " ".join(parts) if not parts.is_empty() else " "

static func _number(value: int) -> String:
	var text: String=str(absi(value))
	var grouped: String=""
	while text.length()>3:
		grouped=","+text.substr(text.length()-3)+grouped
		text=text.substr(0,text.length()-3)
	return ("-" if value<0 else "")+text+grouped

## The 재료 tab's row count (the material stacks the absent grid would list,
## as the store window counts its bag rows).
func _bag_count() -> String:
	var owner: Object=world()
	var material_id: int=int(GACHA.spec(book_id).get("material_id",0))
	if owner==null or material_id<=0:return "0"
	if material_id==26:return "1" if int(owner.gold)>0 else "0"
	return str(GACHA.stacks_of(owner,material_id).stacks.size())

## --- Actions --------------------------------------------------------------------

## Registers the book's material; the first list is drawn then (help 3.).
func _register_material() -> Dictionary:
	if _dragged():return {"ok":true,"ignored_after_drag":true}
	var quoted: Dictionary=quote()
	var material: Dictionary=quoted.get("material",{}) if quoted.get("material") is Dictionary else {}
	if not material.get("ok",false):
		var item: Dictionary=GACHA.spec(book_id)
		return _say("%s이(가) 부족합니다." % str(item.get("material_name","재료")),{"ok":false,"code":"material"})
	if not registered:
		var owner: Object=world()
		var rng := RandomNumberGenerator.new()
		rng.state=owner.rng.state
		listed=GACHA.candidates(GACHA.table(int(GACHA.spec(book_id).gacha_id),GACHA.class_of(owner)),rng)
		owner.rng.state=rng.state
	registered=true
	refresh()
	return {"ok":true,"registered":true,"candidates":listed.size()}

func _change() -> Dictionary:
	if _dragged():return {"ok":true,"ignored_after_drag":true}
	if not registered:return {"ok":false,"code":"not_registered"}
	var changed: Dictionary=GACHA.change_list(world(),book_id,book_uid)
	if not changed.get("ok",false):return _say(str(changed.get("reason","")),changed)
	listed=changed.candidates
	refresh()
	_play_change()
	return changed

func _produce() -> Dictionary:
	if _dragged():return {"ok":true,"ignored_after_drag":true}
	if not registered or listed.is_empty():return {"ok":false,"code":"not_registered"}
	var shown: Array=listed.duplicate(true)
	var done: Dictionary=GACHA.execute_listed(world(),book_id,shown,book_uid)
	last_craft=done
	if not done.get("ok",false):return _say(str(done.get("reason","")),done)
	# The used book stack may be gone: the next 제 작 needs a book again.
	if GACHA.stacks_of(world(),book_id,book_uid).stacks.is_empty():book_uid=""
	registered=false
	listed=[]
	refresh()
	_open_result(shown,done)
	return done

func _open_result(shown: Array, done: Dictionary) -> void:
	var parent: Object=_parent.get_ref() if _parent!=null else null
	if parent==null:return
	if result_window==null:
		result_window=ResultWindow.new()
		var configured: Dictionary=result_window.configure(_pack,hud())
		if not configured.get("ok",false):
			result_window=null
			result_problem=configured
			_say(str(done.get("detail","")),{})
			return
	var opened: Dictionary=result_window.open(parent,shown,done,_presentation_settings())
	result_problem={} if opened.get("ok",false) else opened
	if not opened.get("ok",false):_say(str(done.get("detail","")),{})

func _presentation_settings() -> Dictionary:
	var owner: Object=world()
	var settings: Variant=owner.get("presentation_settings") if owner!=null else null
	return settings if settings is Dictionary else {}

## Compose_Production's Fx_Item_Change clip over the redrawn list.
func _play_change() -> void:
	if not is_open() or _scene.source_tree.is_empty():return
	var located: Dictionary=_locate(_scene,_out,"Compose_All_Layout/Compose_Production_Layout")
	if not located.get("ok",false):return
	var projected: Dictionary=located.player.project_player([located.offset])
	if projected.get("ok",false):projected.player.play("Fx_Item_Change",false)

func _toggle_help() -> Dictionary:
	if _dragged():return {"ok":true,"ignored_after_drag":true}
	if is_instance_valid(_help):
		_help.queue_free()
		_help=null
		return {"ok":true,"help":false}
	if not is_open():return {"ok":false}
	var built: Dictionary=_scene_of(HELP,{"Nd_Popup/Tab/Btn_Help_On":{"activate":Callable(self,"_toggle_help")}},{})
	if not built.get("ok",false):return built
	_help=built.scene
	_help.z_index=5
	_scene.add_child(_help)
	var input:=Control.new()
	input.name="ComposeHelpTouch"
	input.mouse_filter=Control.MOUSE_FILTER_STOP
	input.position=Vector2(-1800,-1200)
	input.size=Vector2(3600,2400)
	input.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventScreenTouch and not event.pressed:_toggle_help())
	_help.add_child(input)
	_help.move_child(input,0)
	return {"ok":true,"help":true}

func help_is_open() -> bool:
	return is_instance_valid(_help)

func _say(text: String, result: Dictionary) -> Dictionary:
	last_message=text
	var owner: Object=hud()
	if owner!=null and owner.has_method("show_message") and not text.is_empty():owner.call("show_message",text)
	return result

func close() -> void:
	if result_window!=null and result_window.is_open():result_window.close()
	if is_instance_valid(_help):_help.queue_free()
	_help=null
	super.close()
