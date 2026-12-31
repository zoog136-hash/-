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
##    share of the draw (Label_Probability).
##  - Nd_Item/Btn_Change: redraws the list for GachaCraft.ChangeCost 아데나.
##  - Btn_Production: book + material + GachaCraftCost (Bonus 2332) 아데나;
##    one cell is picked by GroupSelectProbability and the result screen
##    (Compose_Fullscreen, source_main_gacha_craft_result_window) shows it.
## Compose_Inventory's SlotSet names QuickSlotEdit_SlotSet, absent from the 523
## client: the pack scope leaves it (and the unconnected ToolTip) out
## (build_client523_main_ui_pack WHOLE_SCOPES); its 닫기, 재료 tab, bag count and
## 아데나 stay. TWILIGHT 근사: the 재료 list is one Inventory_Slot_Set line (as
## in the storage, forge and skill awakening windows) with the book's one
## material; a touch on it or on Inventory_Slot1 registers it.
const ROOT="UI/ComposeScene.csb"
const ALL="UI/Compose/Compose_All.csb"
const PRODUCTION="UI/Compose/Compose_Production.csb"
const INVENTORY="UI/Compose/Compose_Inventory.csb"
const CELL="UI/Compose/Compose_Slot.csb"
const SLOT="UI/CommonUi/Common_Slot.csb"
const HELP="UI/Compose/Compose_Popup_HelpBox.csb"
const SET="UI/FloatingUi/Inventory_Slot_Set.csb"
## The line's first slot under the ScrollView's upper edge (Nd_Inventory space).
const SET_LINE=Vector2(2.0,-146.0)
const SET_SLOTS: Array[String]=["Slot_1","Slot_2","Slot_3","Slot_4"]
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
var pictures: int=0
## What the open window shows, for refresh(): its spec, the picture of every
## slot (suffix -> [item class, title]) and the 재료 line.
var _shown_spec: Dictionary={}
var _shown_icons: Dictionary={}
var _line: Dictionary={}
## The quoted material count while the window is built or updated (each count
## proves every stack of the bag), -1 otherwise.
var _quoted_owned: int=-1

func required_members() -> Array[String]:
	return [ROOT,ALL,PRODUCTION,INVENTORY,CELL,SLOT,SET]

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
	_shown_spec=_window_spec()
	return _shown_spec

func _window_spec() -> Dictionary:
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
	_quoted_owned=int(material.owned) if material.get("kind","adena")!="adena" else -1
	var need: String=_number(int(material.get("need",item.get("material_amount",0))))
	# The purse is written under the 재료 list; its full amount is wider than a slot.
	var adena: bool=int(item.get("material_id",0))==26
	spec[C+"Nd_Slot/Inventory_Slot0/Text_Amount"]={"role":"source_text","text":_number(int(quoted.get("books_owned",0)))}
	spec[C+"Nd_Slot/Inventory_Slot1/Text_Amount"]={"role":"source_text","text":need if adena else "%s/%s" % [_number(int(material.get("owned",0))),need],"visible":registered}
	spec[C+"Nd_Slot/Inventory_Slot1/Btn"]={"activate":Callable(self,"_register_material")}
	spec[C+"Nd_Slot/Icon"]={"visible":not registered}
	spec[C+"Fx_Item_Active_Right"]={"visible":not registered}
	var draw_total: int=GACHA.candidate_roll_total(listed)
	for index: int in CELLS:
		var cell: String=C+"Nd_Item/Compose_Slot_%d/" % index
		var has: bool=index<listed.size()
		# A group without an item offline (its rows are test items) has no cell.
		spec[C+"Nd_Item/Compose_Slot_%d" % index]={"visible":has or listed.is_empty()}
		_slot_spec(spec,cell+"Common_Slot/")
		spec[cell+"Common_Slot/Text_Amount"]={"role":"source_text","text":_amount_text(listed[index]) if has else " ","visible":has}
		spec[cell+"Common_Slot/Btn"]={"activate":_open_cell.bind(index),"displaystate":has}
		spec[cell+"Label_Probability"]={"role":"source_text","text":GACHA.group_percent_text(int(listed[index].group_weight),draw_total) if has else " ","visible":has}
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

func _open_cell(index: int) -> Dictionary:
	return _open_item_info(int(listed[index].item_class_id) if index<listed.size() else 0)

func _build_stage() -> Dictionary:
	var built: Dictionary=super._build_stage()
	_quoted_owned=-1
	if not built.get("ok",false):_shown_spec={}
	return built

## Registering the material, 변경 and 제 작 change texts, states and pictures of
## the same nodes: each press used to mount the whole window again (150-220 ms
## on a PC, a second and more on the phone). Anything else is still mounted new.
func refresh() -> Dictionary:
	if not is_open():return super.refresh()
	var started: int=FRAME_HITCH_LOG.now()
	var updated: bool=_update_shown()
	_quoted_owned=-1
	FRAME_HITCH_LOG.detail("ui.gacha_craft_update",started)
	return last_result if updated else super.refresh()

func _update_shown() -> bool:
	if _shown_spec.is_empty() or _line.is_empty() or not is_instance_valid(_line.scene):return false
	var spec: Dictionary=_window_spec()
	var line: Dictionary=_line_spec()
	if not _same_unbound(_shown_spec,spec) or not _same_unbound(_line.spec,line):return false
	if not _apply_changed_bindings(_scene,_out,_shown_spec,spec) or not _apply_changed_bindings(_line.scene,_line.out,_line.spec,line):return false
	_shown_spec=spec
	_line.spec=line
	pictures=0
	var icons: Dictionary=_icons()
	for suffix: String in icons:
		if not _show_icon(_scene,_out,suffix,icons[suffix]):return false
	if not _show_icon(_line.scene,_line.out,LINE_ICON,_line_icon()):return false
	last_result.filled={"ok":true,"pictures":pictures}
	return true

## Puts `icon` in the slot at `suffix`, unless the slot shows it already.
func _show_icon(root: Node2D, out: Dictionary, suffix: String, icon: Array) -> bool:
	if icon!=_shown_icons.get(suffix,[]):
		var located: Dictionary=_locate(root,out,suffix)
		if not located.get("ok",false) or not located.player.set_bound_visible(located.offset,false).get("ok",false):return false
		_shown_icons.erase(suffix)
		if not icon.is_empty() and _icon(root,out,suffix,icon[0],icon[1],true):_shown_icons[suffix]=icon
	if _shown_icons.has(suffix):pictures+=1
	return true

## Slot suffix -> [item class, title], [] for an empty slot.
func _icons() -> Dictionary:
	var item: Dictionary=GACHA.spec(book_id)
	var icons: Dictionary={C+"Nd_Slot/Inventory_Slot0/Sp_IconSample":[book_id,str(item.get("name",""))],
		C+"Nd_Slot/Inventory_Slot1/Sp_IconSample":[int(item.get("material_id",0)),str(item.get("material_name",""))] if registered else []}
	for index: int in CELLS:
		icons[C+"Nd_Item/Compose_Slot_%d/Common_Slot/Sp_IconSample" % index]=[int(listed[index].item_class_id),str(listed[index].name)] if index<listed.size() else []
	return icons

const LINE_ICON="Nd_Slot/Slot_1/Sp_IconSample"
func _line_icon() -> Array:
	var item: Dictionary=GACHA.spec(book_id)
	return [int(item.get("material_id",0)),str(item.get("material_name",""))] if _material_owned()>0 else []

func _slot_spec(spec: Dictionary, p: String) -> void:
	spec[p+"Sp_IconSample"]={"role":"source_asset_slot","visible":false}
	for name: String in SLOT_EXCLUDED:spec[p+name]={"exclude":true}

func _fill(root: Node2D, out: Dictionary) -> Dictionary:
	pictures=0
	_shown_icons={}
	var icons: Dictionary=_icons()
	for suffix: String in icons:_mount_icon(root,out,suffix,icons[suffix])
	var materials: Dictionary=_fill_materials(root,out)
	return {"ok":true,"pictures":pictures} if materials.get("ok",false) else materials

func _mount_icon(root: Node2D, out: Dictionary, suffix: String, icon: Array) -> void:
	if icon.is_empty() or not _icon(root,out,suffix,icon[0],icon[1],true):return
	_shown_icons[suffix]=icon
	pictures+=1

## The 재료 list: the book's material in the bag, in one Inventory_Slot_Set line.
func _fill_materials(root: Node2D, out: Dictionary) -> Dictionary:
	_line={}
	var located: Dictionary=_locate(root,out,"Compose_Inventory_Layout/Nd_Inventory")
	if not located.get("ok",false):return located
	var spec: Dictionary=_line_spec()
	var line_out: Dictionary={}
	var built: Dictionary=_scene_of(SET,spec,line_out)
	if not built.get("ok",false):return built
	built.scene.position=SET_LINE
	(located.player.source_nodes.get(located.offset) as Node2D).add_child(built.scene)
	_mount_icon(built.scene,line_out,LINE_ICON,_line_icon())
	_line={"scene":built.scene,"out":line_out,"spec":spec}
	return {"ok":true}

func _line_spec() -> Dictionary:
	var item: Dictionary=GACHA.spec(book_id)
	var owned: int=_material_owned()
	var spec: Dictionary={"Nd_Slot/Fx_Slot_UnLock":{"exclude":true},"Nd_Slot_Extension":{"exclude":true},"Nd_Slot_Extension_Lock":{"exclude":true}}
	for index: int in SET_SLOTS.size():
		var slot: String="Nd_Slot/"+SET_SLOTS[index]+"/"
		var has: bool=index==0 and owned>0
		var counted: bool=has and int(item.material_id)!=26
		_slot_spec(spec,slot)
		spec[slot+"Sp_Select"]={"visible":has and registered}
		spec[slot+"Text_Amount"]={"role":"source_text","text":_number(owned) if counted else " ","visible":counted}
		if has:spec[slot+"Btn"]={"activate":Callable(self,"_register_material")}
	return spec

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

## The book's material in the bag (아데나: the purse).
func _material_owned() -> int:
	if _quoted_owned>=0:return _quoted_owned
	var owner: Object=world()
	var item: Dictionary=GACHA.spec(book_id)
	if owner==null or item.is_empty():return 0
	return int(owner.gold) if int(item.material_id)==26 else int(GACHA._material(owner,item,0).owned)

## The 재료 tab's count: the kinds its list holds.
func _bag_count() -> String:
	return "1" if _material_owned()>0 else "0"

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
	if help_is_open():
		_help_box.close()
		return {"ok":true,"help":false}
	if not is_open():return {"ok":false}
	var opened: Dictionary=_open_help(HELP)
	return {"ok":true,"help":true} if opened.get("ok",false) else opened

func help_is_open() -> bool:
	return _help_box!=null and _help_box.is_open()

func _say(text: String, result: Dictionary) -> Dictionary:
	last_message=text
	var owner: Object=hud()
	if owner!=null and owner.has_method("show_message") and not text.is_empty():owner.call("show_message",text)
	return result

func close() -> void:
	if result_window!=null and result_window.is_open():result_window.close()
	super.close()
