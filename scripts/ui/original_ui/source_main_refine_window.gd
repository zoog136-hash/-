extends RefCounted
## The original 523 질서의 연금 window: RefineScene with Refine_All (frame,
## title, close, +100/+1000/Min/Max/직접입력, 연금 시작 with its Adena cost,
## system message, "연금술 재료가 없습니다."), Refine_Item (대상 아이템 /
## 기본재료 / 특수재료 slots, 최소·최대 수량, 성공 확률) and Refine_Inventory
## (연금 재료: one original Inventory_Slot_Set row of four Common_Slots per
## line). Every rule, roll, cost and save stays in
## scripts/refine523/bless_refine523_service.gd; this file mounts original
## nodes and routes their buttons.
## +100/+1000/직접입력 register an amount between the table's Min and Max:
## the tables give no formula for it, so its chance is the straight line
## between MinProbability and MaxProbability (TWILIGHT 근사, shown as such).
## A saved result plays the client's own sequence (source_alchemy_roulette.gd):
## the material beam, the turning Refine_Roulette, its stop and the success or
## failure clip. The crystal ball (점술) is stored hidden in Refine_All and
## lacks a verified source binding (docs/bless_refine523_missing_rules.md); the
## ball and desk of the help pictures belong to an older background.
## 연금 시작 asks first with the client's own words (UITextData_Korean 48262,
## HelpBox_Refine 4쪽).
## The 전체 / 장비 / 소모 / 기타 bag tabs filter the 연금 재료 slots with the
## bag's own split (targets are equipment, 상급 축복의 가루 by its catalog row),
## and the 기본재료 slot / 재료 button show the powder owned (TWILIGHT 근사 of
## the client's item tooltip). Btn_Help opens the original HelpBox_Refine.
const Scene=preload("res://scripts/ui/original_ui/sprite_scene.gd")
const NamedTree=preload("res://scripts/ui/original_ui/source_main_named_tree.gd")
const SourceImages=preload("res://scripts/ui/source523_image_assets.gd")
const ItemIdentity=preload("res://scripts/ui/source523_item_identity.gd")
const NativeIcons=preload("res://scripts/ui/original_ui/source_native_icon_scenes.gd")
const ORDER=preload("res://scripts/refine523/order_equipment.gd")
const SERVICE=preload("res://scripts/refine523/bless_refine523_service.gd")
const RULES=preload("res://scripts/refine523/bless_refine523_rules.gd")
const COMPLETE=preload("res://scripts/ui/original_ui/source_complete_ui_scope.gd")
const EnchantWindow=preload("res://scripts/ui/original_ui/source_main_enchant_window.gd")
const ClipRest=preload("res://scripts/ui/original_ui/source_clip_rest.gd")
const HelpBox=preload("res://scripts/ui/original_ui/source_main_help_box.gd")
const ROOT="UI/RefineScene.csb"
const ALL="UI/Refine/Refine_All.csb"
const ROULETTE="UI/Refine/Refine_Roulette.csb"
const ROULETTE_PROJECT=2676
const ITEM="UI/Refine/Refine_Item.csb"
const INVENTORY="UI/Refine/Refine_Inventory.csb"
const REFINE_SLOT="UI/Refine/Refine_Slot.csb"
const SET="UI/FloatingUi/Inventory_Slot_Set.csb"
const DEF=preload("res://scripts/resources/current523_definition_rows.gd")
## [table, row]: the client's sentences of this window.
const TEXT_CONFIRM: Array=["UITextData_Korean",48262]
const TEXT_NO_TARGET: Array=["UITextData_Korean",48272]
const TEXT_SUCCESS: Array=["UIErrorTextData_Korean",17881]
const TEXT_FAILURE: Array=["UIErrorTextData_Korean",17821]
## The slot rows the 연금 재료 panel shows, filled or not.
const SLOT_ROWS: int=5
const SLOT="UI/CommonUi/Common_Slot.csb"
const PREVIEW="UI/Refine/Refine_Popup_Result.csb"
const PREVIEW_TARGET="UI/Refine/Refine_List_Result_Target.csb"
const PREVIEW_SLOT="UI/Refine/Refine_Slot_Result.csb"
const PREVIEW_GRADE="UI/CommonUi/Common_Slot_Grade.csb"
const PREVIEW_INDEX="res://data/ui/current523_refine_preview_index.json"
const PREVIEW_SHA="c60044359e8c15a3875d5ac23df2634ecb307424dd04ac1b49d0c1e6abcea623"
const PREVIEW_LIST="Nd_Material/ListView/Panel_Result/ListView"
const PREVIEW_ICON="Panel/CommonSlot/CommonSlot/Sp_IconSample"
## Common_Slot keeps its button, frame, item picture, selection and amount.
const SLOT_BUTTON=15728
const SLOT_BACKGROUND=15316
const SLOT_ICON=15012
const SLOT_SELECT=9004
const SLOT_AMOUNT=6880
const MEMBER_SCOPES={SLOT:[SLOT_BUTTON,SLOT_BACKGROUND,SLOT_ICON,SLOT_SELECT,SLOT_AMOUNT]}
const REQUIRED: Array[String]=[ROOT,ALL,ITEM,INVENTORY,REFINE_SLOT,SET,SLOT]
const P_ALL="Refine_All_Layout/"
const P_ITEM="Refine_All_Layout/Refine_Item/Nd_Slot/"
const P_INV="Refine_All_Layout/Refine_Inventory/Nd_Inventory/"
const ROULETTE_ITEMS="Nd_Slot/Panel_Clipping/Nd_Item/"
const Roulette=preload("res://scripts/ui/original_ui/source_alchemy_roulette.gd")
const ITEM_PAGE=P_ALL+"Refine_Item"
## The slots a chosen target fills: itself and the powder.
const FX_SLOTS: Array[String]=["Nd_Slot_Target/Refine_Slot","Nd_Slot/Refine_Slot"]
const RESULT_FIELDS: Array[String]=["Refine_Item","Refine_Inventory","Nd_ButtonSet","Btn_Alchemy","Btn_Help","Nd_TopMenu/Btn_Close"]
const SET_SLOTS: Array[String]=["Slot_1","Slot_2","Slot_3","Slot_4"]
const TABS: Array[String]=["all","equip","consume","etc"]
const TAB_NODES={"all":"Btn_All","equip":"Btn_Equipment","consume":"Btn_Consume","etc":"Btn_Etc"}
## The item pictures of the 대상 아이템 and 기본재료 slots.
const ICONS: Array[String]=[P_ITEM+"Nd_Slot_Target/Refine_Slot/Nd_Slot/Common_Slot/Sp_IconSample",P_ITEM+"Nd_Slot/Refine_Slot/Nd_Slot/Common_Slot/Sp_IconSample"]
## Vertical pitch between slot rows: the authored horizontal slot pitch of
## Inventory_Slot_Set (-117, -41, 35, 111), as the main inventory uses.
const ROW_PITCH: float=76.0
const ROW_TAIL: float=40.0
signal closed
var _pack: RefCounted
var _tree: RefCounted
var _hud: WeakRef
var _world: WeakRef
var _parent: WeakRef
var _help_box: RefCounted
var chaos: RefCounted
var _scene: Node2D
var _outcome: Node2D
var _roulette: RefCounted
var _committing: bool=false
## One 연금 시작 question is answered once.
var _ticket: int=0
## Empty slot rows by line, moved from one stage to the next.
var _blank_rows: Dictionary={}
## The target was just put on its slot: Fx_Registration plays once.
var _registered: bool=false
var _preview: Node2D
var _preview_tree: RefCounted
var _covered_fields: Array[Node2D]=[]
var _selected: String=""
var _shown_order: Array=[]
var _mode: String="min"
var _amount_editor: LineEdit
var _tab: String="all"
var _notice: String=""
var _scroll_content: Node2D
var _scroll_top: float=0.0
var _scroll_bottom: float=0.0
var _scroll_y: Variant=null
var _drag: bool=false
var _moved: float=0.0
var _last_out: Dictionary={}
## What the page shows now: its scene, spec, listed items, further slot rows and
## the two item pictures. {} for a page that is built again (after a result).
var _drawn: Dictionary={}
var last_result: Dictionary={}

func configure(pack: RefCounted, hud: Node) -> Dictionary:
	for member: String in REQUIRED:
		if not pack.manifest.get("scenes",{}).has(member):return {"ok":false,"handled":false,"code":"source_refine_window_member_missing","member":member}
	_pack=pack
	_tree=NamedTree.new(pack,MEMBER_SCOPES)
	_hud=weakref(hud)
	return {"ok":true,"configured":true}

func open_menu(parent: Node, world: Node) -> Dictionary:
	if is_open():return last_result
	if is_instance_valid(parent) and is_instance_valid(world) and RULES.installed():
		var choice=preload("res://scripts/ui/original_ui/source_chaos_catalog.gd").new()
		if choice.present(self,parent):
			_parent=weakref(parent)
			_world=weakref(world)
			chaos=choice
			last_result={"ok":true,"handled":true,"member":choice.member}
			return last_result
	return open(parent,world)

func is_open() -> bool:
	if chaos!=null:return is_instance_valid(chaos.scene)
	return is_instance_valid(_scene) and not _scene.is_queued_for_deletion()

func open(parent: Node, world: Node) -> Dictionary:
	if not is_instance_valid(parent) or not is_instance_valid(world):return _fail("source_refine_window_host_unavailable")
	if not RULES.installed():return _fail("source_refine_window_definitions_not_installed")
	if modal_input_scene()!=null:return last_result
	_parent=weakref(parent)
	_world=weakref(world)
	_selected=""
	_mode="min"
	_tab="all"
	_notice=""
	_scroll_y=null
	return _stage()

func refresh() -> Dictionary:
	if chaos!=null or _committing:return last_result
	return _stage() if is_open() else {"ok":true,"handled":false}

## A result is being saved or its roulette has not stopped yet.
func revealing() -> bool:
	if chaos!=null:return chaos.committing or (chaos.roulette!=null and not chaos.roulette.settled())
	return _committing or (_roulette!=null and not _roulette.settled())

func outcome_input_scene() -> Node2D:
	return _outcome if is_instance_valid(_outcome) and not _outcome.is_queued_for_deletion() else null

func modal_input_scene() -> Node2D:
	return _preview if is_instance_valid(_preview) and not _preview.is_queued_for_deletion() else outcome_input_scene()

func close() -> void:
	if chaos!=null:
		chaos.close()
		chaos=null
	if _help_box!=null:_help_box.close()
	dismiss_preview()
	var previous: Node2D=_scene
	_scene=null
	_outcome=null
	_roulette=null
	_drawn={}
	_covered_fields.clear()
	_scroll_content=null
	if is_instance_valid(_amount_editor):
		_amount_editor.queue_free()
		_amount_editor=null
	if is_instance_valid(previous) and not previous.is_queued_for_deletion():
		previous.hide()
		previous.queue_free()

func selected() -> String:
	return _selected

func mode() -> String:
	return _mode

func tab() -> String:
	return _tab

func node_keys() -> Dictionary:
	return _last_out

## --- Model ------------------------------------------------------------------

## Bag entries of the 연금 재료 panel: every 질서의 연금 target the service
## lists (with its ItemClass for the picture), then the owned 상급 축복의 가루.
func _materials(world: Node, snapshot: Dictionary) -> Array[Dictionary]:
	var rows: Array[Dictionary]=[]
	for row: Dictionary in snapshot.get("refine",[]):
		var info: Dictionary=SERVICE.equipment(world,str(row.uid))
		if not info.get("ok",false):continue
		var entry: Dictionary=row.duplicate(true)
		entry["kind"]="target"
		entry["item_class_id"]=int(info.item_class_id)
		entry["name"]=str(info.name)
		entry["enchant"]=int(info.enchant)
		rows.append(entry)
	if int(snapshot.get("powder",0))>0:
		rows.append({"kind":"powder","uid":"","item_class_id":RULES.ADVANCED_BLESS_POWDER_ITEM,"name":_item_name(RULES.ADVANCED_BLESS_POWDER_ITEM),"amount":int(snapshot.powder)})
	return rows

## The 연금 재료 entries of the current bag tab (the bag's own 장비 / 소모 /
## 기타 split: targets are equipment, the powder by its catalog record).
func _shown(world: Node, materials: Array[Dictionary]) -> Array[Dictionary]:
	if _tab=="all":return materials
	var out: Array[Dictionary]=[]
	for entry: Dictionary in materials:
		if _kind(world,entry)==_tab:out.append(entry)
	return out

static func _kind(world: Node, entry: Dictionary) -> String:
	if entry.kind=="target":return "equip"
	var record: Variant=world.call("_find_catalog_item_record",str(entry.name)) if world!=null and world.has_method("_find_catalog_item_record") else {}
	return preload("res://scripts/ui/original_ui/source_main_storage_window.gd").kind_of(record if record is Dictionary else {},false)

static func _item_name(item_class_id: int) -> String:
	var row: Dictionary=RULES.item_row(item_class_id)
	var info: Dictionary=SERVICE.D.definition_id(str(item_class_id)).get("native_record",{})
	return str(info.get("name",row.get("Name",""))).get_slice(" · 원본#",0)

func _target(materials: Array[Dictionary]) -> Dictionary:
	for entry: Dictionary in materials:
		if entry.kind=="target" and str(entry.uid)==_selected:return entry
	return {}

## --- Stage ------------------------------------------------------------------

## What the bag holds for this window. One tap reads it once.
func _owned(world: Node) -> Dictionary:
	var snapshot: Dictionary=ORDER.snapshot(world)
	return {"snapshot":snapshot,"materials":_materials(world,snapshot)}

func _stage(owned: Dictionary={}) -> Dictionary:
	if modal_input_scene()!=null:return last_result
	var parent: Object=_parent.get_ref() if _parent!=null else null
	var world: Node=_world.get_ref() if _world!=null else null
	if parent==null or world==null:return _fail("source_refine_window_host_unavailable")
	if owned.is_empty():owned=_owned(world)
	var snapshot: Dictionary=owned.snapshot
	var materials: Array[Dictionary]=owned.materials
	var target: Dictionary=_target(materials)
	if target.is_empty():_selected=""
	var quote: Dictionary=ORDER.quote(world,_selected,_mode) if not target.is_empty() else {}
	var shown: Array[Dictionary]=_shown(world,materials)
	var spec: Dictionary=_spec(snapshot,materials,target,quote,shown)
	if _redraw(spec,target,shown):return _report(snapshot,materials,target,quote,shown)
	var out: Dictionary={}
	var built: Dictionary=_tree.scene_of(ROOT,spec,out)
	if not built.get("ok",false):
		last_result=built
		return built
	var next: Node2D=built.scene
	var duplicates: Dictionary=_tree.duplicate_paths.duplicate()
	if not target.is_empty():
		for index: int in ICONS.size():_slot_picture(next,out,ICONS[index],_slot_items(target)[index],str(target.name) if index==0 else "")
	var filled: Dictionary=_fill_inventory(next,out,shown)
	if not filled.get("ok",false):
		next.free()
		last_result=filled
		return filled
	var previous: Node2D=_scene
	# RefineScene is laid out on the 1200x675 design frame.
	next.position=Vector2(0.0,0.0)
	parent.add_child(next)
	next.z_index=150
	_scene=next
	_last_out=out
	_drawn={"scene":next,"spec":spec,"listed":_listed(shown),"rows":filled.rows,"slots":_slot_items(target),"selected":"","duplicates":duplicates}
	_bind_scroll(next,out,int(filled.lines))
	# Slot buttons above the ScrollView's drag area keep their taps.
	EnchantWindow._input_below_content(next,out,P_INV+"ScrollView")
	if is_instance_valid(previous) and not previous.is_queued_for_deletion():
		previous.hide()
		previous.queue_free()
	return _report(snapshot,materials,target,quote,shown)

## Brings the page to the current state by changing only the texts, marks,
## buttons and pictures that differ, so a tap builds no scene. False when other
## items are listed or the page cannot take a difference; _stage then builds it.
func _redraw(spec: Dictionary, target: Dictionary, shown: Array[Dictionary]) -> bool:
	if _drawn.is_empty() or not is_open() or _drawn.scene!=_scene or _drawn.listed!=_listed(shown):return false
	if not EnchantWindow._apply(_scene,_last_out,_drawn.spec,spec,_drawn.duplicates):return false
	_drawn.spec=spec
	for line: int in range(1,_drawn.rows.size()+1):
		var row: Dictionary=_drawn.rows[line-1]
		var wanted: Dictionary=_further_row_spec(shown,line)
		if not EnchantWindow._apply(row.scene,row.out,row.spec,wanted):return false
		row.spec=wanted
	var items: Array[int]=_slot_items(target)
	for index: int in ICONS.size():
		if items[index]==_drawn.slots[index]:continue
		if items[index]>0 and _slot_picture(_scene,_last_out,ICONS[index],items[index],str(target.name) if index==0 else ""):continue
		if not EnchantWindow._no_picture(_scene,_last_out,ICONS[index]):return false
	_drawn.slots=items
	if is_instance_valid(_scroll_content):_scroll_content.position.y=_scroll_top if _scroll_y==null else clampf(float(_scroll_y),_scroll_bottom,_scroll_top)
	return true

## The listed items by what a slot row is built from.
static func _listed(shown: Array[Dictionary]) -> Array:
	return shown.map(func(entry: Dictionary) -> Array:return [entry.kind,entry.uid,entry.item_class_id,entry.name])

## The items of the 대상 아이템 and 기본재료 slots (0: empty).
static func _slot_items(target: Dictionary) -> Array[int]:
	var items: Array[int]=[0,0]
	if not target.is_empty():items=[int(target.item_class_id),RULES.ADVANCED_BLESS_POWDER_ITEM]
	return items

## The slot lights and the notice of the page just drawn, and what it shows.
func _report(snapshot: Dictionary, materials: Array[Dictionary], target: Dictionary, quote: Dictionary, shown: Array[Dictionary]) -> Dictionary:
	_shown_order=target.get("identity",[])
	last_result={"ok":true,"handled":true,"member":ROOT,"materials":materials.size(),"targets":materials.filter(func(e: Dictionary) -> bool: return e.kind=="target").size(),
		"selected":_selected,"mode":_mode,"tab":_tab,"shown":shown.size(),"quote_ok":quote.get("ok",false),"quote_reason":str(quote.get("reason","")),"pictures":_pictures(shown),"notice":_notice,"powder":int(snapshot.get("powder",0)),"gold":int(snapshot.get("gold",0))}
	_play_slots()
	var notice: Dictionary=NamedTree.locate(_scene,_last_out,P_ALL+"Label_Notice")
	if notice.get("ok",false):
		if not _notice.is_empty() or (not target.is_empty() and not quote.get("ok",false)):last_result["notice_visible"]=ClipRest.play(notice.player,"Notice_On",false)
		else:_rest_notice(notice)
	return last_result

## No message to fade: the clip ends, and the label keeps what the page says.
func _rest_notice(notice: Dictionary) -> void:
	var label: Node2D=notice.player.source_nodes[notice.offset]
	var shown: bool=label.visible
	ClipRest.rest(notice.player)
	label.visible=shown

## The item pictures the page shows.
func _pictures(shown: Array[Dictionary]) -> int:
	var count: int=0
	for suffix: String in ICONS:count+=int(_picture_shown(_scene,_last_out,suffix))
	for index: int in shown.size():
		var line: int=index/SET_SLOTS.size()
		var row: Dictionary={"scene":_scene,"out":_last_out} if line==0 else _drawn.rows[line-1]
		count+=int(_picture_shown(row.scene,row.out,"Nd_Slot/"+SET_SLOTS[index%SET_SLOTS.size()]+"/Sp_IconSample"))
	return count

static func _picture_shown(root: Node2D, out: Dictionary, suffix: String) -> bool:
	var located: Dictionary=NamedTree.locate(root,out,suffix)
	return located.get("ok",false) and located.player.source_nodes[located.offset].visible

func _spec(snapshot: Dictionary, materials: Array[Dictionary], target: Dictionary, quote: Dictionary, shown: Array[Dictionary]) -> Dictionary:
	var spec: Dictionary={}
	# Particle/animation layers with no data role here stay out of the scene.
	# The roulette is mounted on its own when a result is saved.
	spec[P_ALL+"Refine_Roulette"]={"exclude":true}
	# 점술, a separate paid forecast of the client: not in this game.
	spec[P_ALL+"Fx_Refine_MagicBall"]={"exclude":true}
	# The beam and slot layers rest invisible until their clip plays.
	for fx: String in ["Fx_Root","Nd_Slot/Fx_Light","Nd_Slot/Fx_Inventory_Slot","Nd_Slot/Sp_Frame_Light_01","Nd_Slot/Sp_Frame_Light_02"]:
		spec[P_ITEM+"Nd_Slot_Special/Refine_Slot/"+fx]={"exclude":true}
	for fx: String in ["Fx_Popup_RightBottom","Fx_Popup_LeftUp","ToolTip"]:spec[P_INV+fx]={"exclude":true}
	spec[P_INV+"ScrollView/Inventory_Slot_Set/Nd_Slot/Fx_Slot_UnLock"]={"exclude":true}
	spec[P_INV+"ScrollView/Inventory_Slot_Set/Nd_Slot_Extension"]={"exclude":true}
	spec[P_INV+"ScrollView/Inventory_Slot_Set/Nd_Slot_Extension_Lock"]={"exclude":true}
	spec[P_ALL+"Btn_Alchemy/Normal/Fx_Active"]={"exclude":true}
	# Frame.
	spec[P_ALL+"Nd_TopMenu/Btn_Close"]={"activate":Callable(self,"_close_requested")}
	spec[P_ALL+"Btn_Help"]={"activate":Callable(self,"_help")}
	# Min / Max are the two registered amounts the tables give. +100 / +1000 /
	# 직접 입력 register an amount between them: its chance is the straight
	# line between the table's MinProbability and MaxProbability (TWILIGHT 근사,
	# bless_refine523_rules.registration "amount:N").
	spec[P_ALL+"Nd_ButtonSet/Btn_Min"]={"activate":Callable(self,"_set_mode").bind("min"),"displaystate":not target.is_empty()}
	spec[P_ALL+"Nd_ButtonSet/Btn_Max"]={"activate":Callable(self,"_set_mode").bind("max"),"displaystate":not target.is_empty()}
	spec[P_ALL+"Nd_ButtonSet/Btn_100"]={"activate":Callable(self,"_amount_step").bind(100),"displaystate":not target.is_empty()}
	spec[P_ALL+"Nd_ButtonSet/Btn_1000"]={"activate":Callable(self,"_amount_step").bind(1000),"displaystate":not target.is_empty()}
	spec[P_ALL+"Nd_ButtonSet/Btn_Input"]={"activate":Callable(self,"_amount_input"),"displaystate":not target.is_empty()}
	var can: bool=quote.get("ok",false)
	spec[P_ALL+"Btn_Alchemy"]={"activate":Callable(self,"_refine_requested"),"displaystate":can}
	spec[P_ALL+"Btn_Alchemy/Normal"]={"visible":can}
	spec[P_ALL+"Btn_Alchemy/Disabled"]={"visible":not can}
	var cost: int=int(quote.get("cost",target.get("cost",0))) if not target.is_empty() else 0
	spec[P_ALL+"Btn_Alchemy/Normal/Label_Amount"]={"role":"source_text","text":_number(cost)}
	var notice: String=_notice
	if notice.is_empty() and not target.is_empty() and not can:notice=str(quote.get("reason",""))
	var targets: int=materials.filter(func(e: Dictionary) -> bool: return e.kind=="target").size()
	if notice.is_empty() and target.is_empty() and targets>0:notice=_text(TEXT_NO_TARGET)
	# Label_Notice is the original 연금술 시스템 메세지 slot (REFINE_ALL\LABEL_NOTICE):
	# the developer ContentsControl note (refine_contents_enabled) is not drawn
	# over the window; release builds never showed it.
	spec[P_ALL+"Label_Notice"]={"role":"source_text","text":notice,"visible":not notice.is_empty()}
	spec[P_ALL+"Nd_NoItem"]={"visible":targets==0}
	# Refine_Item: target, basic material (상급 축복의 가루), special (held).
	var has: bool=not target.is_empty()
	var min_amount: int=int(target.get("min",0))
	var max_amount: int=int(target.get("max",0))
	var amount: int=amount_of(target)
	var percent: String=percent_of(target)
	if _mode.begins_with("amount:") and preload("res://scripts/boot/build_flags.gd").developer_ui():percent+=" (TWILIGHT 근사)"
	spec[P_ITEM+"Nd_Probability"]={"visible":has}
	spec[P_ITEM+"Nd_Probability/Label"]={"role":"source_text","text":"성공 확률 %s" % percent}
	for slot: String in ["Nd_Slot","Nd_Slot_Target","Nd_Slot_Special"]:
		var key: String=P_ITEM+slot+"/Refine_Slot/Nd_Slot/"
		# 기본재료 opens with a target (HelpBox_Refine 1쪽).
		spec[key+"Nd_Lock"]={"visible":slot=="Nd_Slot_Special" or (slot=="Nd_Slot" and not has)}
		spec[key+"Common_Slot/Sp_IconSample"]={"role":"source_asset_slot","visible":false}
		spec[key+"Common_Slot/Sp_Select"]={"visible":false}
		spec[key+"Common_Slot/Text_Amount"]={"role":"source_text","text":str(amount) if slot=="Nd_Slot" else "","visible":slot=="Nd_Slot" and has}
	spec[P_ITEM+"Nd_Slot_Target/Refine_Slot/Nd_Slot/Common_Slot/Btn"]={"activate":Callable(self,"_clear_target")}
	spec[P_ITEM+"Nd_Slot/Refine_Slot/Nd_Slot/Common_Slot/Btn"]={"activate":Callable(self,"_powder_info")}
	spec[P_ITEM+"Nd_Slot_Special/Refine_Slot/Nd_Slot/Common_Slot/Btn"]={"activate":Callable(self,"_special_info")}
	spec[P_ITEM+"Btn_Material"]={"activate":Callable(self,"_preview_requested")}
	spec[P_ITEM+"Nd_Slot/Nd_TextSet"]={"visible":has}
	# One material only: nothing to replace it with.
	spec[P_ITEM+"Nd_Slot/Nd_TextSet/Btn_Replace"]={"exclude":true}
	spec[P_ITEM+"Nd_Slot/Nd_TextSet/Label_Min"]={"role":"source_text","text":"최소:%d" % min_amount}
	spec[P_ITEM+"Nd_Slot/Nd_TextSet/Label_Max"]={"role":"source_text","text":"최대:%d" % max_amount}
	spec[P_ITEM+"Nd_Slot_Special/Nd_TextSet"]={"visible":false}
	# The recipe caption has no table text: its authored placeholder stays hidden.
	spec[P_ALL+"Refine_Item/Nd_Recipe"]={"visible":false}
	# Refine_Inventory: the authored first row; further rows are added in _fill_inventory.
	spec[P_INV+"ScrollView"]={"role":"source_scroll","input":Callable(self,"_scroll_input")}
	# "2/80" of the client is the bag's slot limit; this bag has none.
	spec[P_INV+"Nd_Number/Label_Count"]={"role":"source_text","text":str(materials.size())}
	for tab_name: String in TABS:
		spec[P_INV+"Tab/"+TAB_NODES[tab_name]+"_On"]={"visible":tab_name==_tab}
		spec[P_INV+"Tab/"+TAB_NODES[tab_name]+"_Off"]={"visible":tab_name!=_tab,"activate":Callable(self,"_set_tab").bind(tab_name)}
	var first: Dictionary=_row_spec(shown,0,P_INV+"ScrollView/Inventory_Slot_Set/Nd_Slot/")
	spec.merge(first,true)
	return spec

## Spec of one Inventory_Slot_Set line (four slots from `line`*4).
func _row_spec(materials: Array[Dictionary], line: int, prefix: String) -> Dictionary:
	var spec: Dictionary={}
	for index: int in range(SET_SLOTS.size()):
		var key: String=prefix+SET_SLOTS[index]+"/"
		var at: int=line*SET_SLOTS.size()+index
		var entry: Dictionary=materials[at] if at<materials.size() else {}
		spec[key+"Sp_IconSample"]={"role":"source_asset_slot","visible":false}
		spec[key+"Sp_Select"]={"visible":not entry.is_empty() and entry.kind=="target" and str(entry.uid)==_selected}
		var text: String=""
		if not entry.is_empty():text=str(entry.amount) if entry.kind=="powder" else ("+%d" % int(entry.enchant) if int(entry.enchant)>0 else "")
		spec[key+"Text_Amount"]={"role":"source_text","text":text,"visible":not text.is_empty()}
		spec[key+"Btn"]={"activate":Callable(self,"_slot_pressed").bind(at)}
	return spec

## Spec of a line below the authored first one, a scene of its own.
func _further_row_spec(materials: Array[Dictionary], line: int) -> Dictionary:
	var spec: Dictionary=_row_spec(materials,line,"Nd_Slot/")
	for part: String in ["Nd_Slot/Fx_Slot_UnLock","Nd_Slot_Extension","Nd_Slot_Extension_Lock"]:spec[part]={"exclude":true}
	return spec

func _fill_inventory(root: Node2D, out: Dictionary, materials: Array[Dictionary]) -> Dictionary:
	var rows: Array[Dictionary]=[]
	var lines: int=maxi(1,ceili(float(materials.size())/float(SET_SLOTS.size())))
	for index: int in range(SET_SLOTS.size()):
		_forward_scroll(root,out,P_INV+"ScrollView/Inventory_Slot_Set/Nd_Slot/"+SET_SLOTS[index]+"/Btn")
		if index>=materials.size():continue
		_slot_picture(root,out,P_INV+"ScrollView/Inventory_Slot_Set/Nd_Slot/"+SET_SLOTS[index]+"/Sp_IconSample",int(materials[index].item_class_id),str(materials[index].name))
	var authored: Dictionary=NamedTree.locate(root,out,P_INV+"ScrollView/Inventory_Slot_Set")
	if not authored.get("ok",false):return authored
	var row: Variant=authored.player.source_nodes.get(authored.offset)
	if not row is Node2D or row.get_parent()==null:return _fail("source_refine_window_slot_row_missing")
	for line: int in range(lines,SLOT_ROWS):
		var blank: Dictionary=blank_row(line,row,ROW_PITCH*float(line),_scroll_input)
		if not blank.get("ok",false):return blank
	for line: int in range(1,lines):
		var row_out: Dictionary={}
		var spec: Dictionary=_further_row_spec(materials,line)
		var built: Dictionary=_tree.scene_of(SET,spec,row_out)
		if not built.get("ok",false):return built
		var scene: Node2D=built.scene
		scene.position=row.position+Vector2(0.0,ROW_PITCH*float(line))
		row.get_parent().add_child(scene)
		for index: int in range(SET_SLOTS.size()):
			_forward_scroll(scene,row_out,"Nd_Slot/"+SET_SLOTS[index]+"/Btn")
			var at: int=line*SET_SLOTS.size()+index
			if at>=materials.size():continue
			_slot_picture(scene,row_out,"Nd_Slot/"+SET_SLOTS[index]+"/Sp_IconSample",int(materials[at].item_class_id),str(materials[at].name))
		rows.append({"scene":scene,"out":row_out,"spec":spec})
	return {"ok":true,"rows":rows,"lines":lines}

## The empty row of `line`, `below` the authored `first` row. It stays parented
## to the stage it was last shown in, so it is freed with that stage.
func blank_row(line: int, first: Node2D, below: float, drag: Callable=Callable()) -> Dictionary:
	var row: Variant=_blank_rows.get(line)
	if not is_instance_valid(row):
		var spec: Dictionary={"Sp_IconSample":{"role":"source_asset_slot","visible":false},"Sp_Select":{"visible":false},"Text_Amount":{"visible":false},
			"Nd_Slot/Fx_Slot_UnLock":{"exclude":true},"Nd_Slot_Extension":{"exclude":true},"Nd_Slot_Extension_Lock":{"exclude":true}}
		for slot: String in SET_SLOTS:spec["Nd_Slot/"+slot+"/Btn"]={"activate":_empty_slot}
		var out: Dictionary={}
		var built: Dictionary=_tree.scene_of(SET,spec,out)
		if not built.get("ok",false):return built
		row=built.scene
		if drag.is_valid():
			for slot: String in SET_SLOTS:_forward_scroll(row,out,"Nd_Slot/"+slot+"/Btn")
		_blank_rows[line]=row
	elif row.get_parent()!=null:row.get_parent().remove_child(row)
	row.position=first.position+Vector2(0.0,below)
	first.get_parent().add_child(row)
	return {"ok":true}

func _empty_slot() -> Dictionary:
	return {"ok":true,"empty_slot":true}

## Dragging over a slot scrolls the list (the slot button keeps its tap).
func _forward_scroll(root: Node2D, out: Dictionary, suffix: String) -> void:
	var located: Dictionary=NamedTree.locate(root,out,suffix)
	if not located.get("ok",false):return
	var node: Variant=located.player.source_nodes.get(located.offset)
	var button: Variant=(node.get_meta("source_button") if node.has_meta("source_button") else null) if is_instance_valid(node) else null
	var area: Variant=button.get("_input_area") if is_instance_valid(button) else null
	if area is Control:preload("res://scripts/ui/original_ui/source_button_router.gd").connect_list_input(area,_scroll_input)

func _slot_picture(root: Node2D, out: Dictionary, suffix: String, item_class_id: int, title: String) -> bool:
	var located: Dictionary=NamedTree.locate(root,out,suffix)
	if not located.get("ok",false):return false
	var info: Dictionary=SourceImages.describe_item_class(item_class_id,title)
	return NativeIcons.show_item(located.player,located.offset,info,_hud.get_ref())

## Rows below the authored one extend the original scroll content; the
## content moves from its authored top down to the last row.
func _bind_scroll(root: Node2D, out: Dictionary, lines: int) -> void:
	_scroll_content=null
	var authored: Dictionary=NamedTree.locate(root,out,P_INV+"ScrollView/Inventory_Slot_Set")
	if not authored.get("ok",false):return
	var row: Variant=authored.player.source_nodes.get(authored.offset)
	if not row is Node2D:return
	var content: Node=row.get_parent()
	var row_offset: float=row.position.y
	while content!=null and content.name!="SourceOriginalScrollContent":
		if content is Node2D:row_offset+=(content as Node2D).position.y
		content=content.get_parent()
	if not content is Node2D:return
	_scroll_content=content
	_scroll_top=content.position.y
	var last_row_bottom: float=row_offset+ROW_PITCH*float(lines-1)+ROW_TAIL
	_scroll_bottom=minf(_scroll_top,-last_row_bottom)
	if _scroll_y!=null:_scroll_content.position.y=clampf(float(_scroll_y),_scroll_bottom,_scroll_top)

func _scroll_input(event: InputEvent) -> void:
	if not is_instance_valid(_scroll_content):return
	if event is InputEventScreenTouch or (event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT):
		_drag=event.pressed
		if event.pressed:_moved=0.0
		return
	var delta: float=0.0
	if event is InputEventScreenDrag:delta=event.relative.y
	elif event is InputEventMouseMotion and _drag:delta=event.relative.y
	elif event is InputEventMouseButton and event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
		delta=ROW_PITCH*(1.0 if event.button_index==MOUSE_BUTTON_WHEEL_UP else -1.0)
	if delta==0.0:return
	var scale_y: float=absf(_scroll_content.get_global_transform_with_canvas().get_scale().y)
	if scale_y>0.0 and not event is InputEventMouseButton:delta/=scale_y
	_moved+=absf(delta)
	_scroll_content.position.y=clampf(_scroll_content.position.y+delta,_scroll_bottom,_scroll_top)
	_scroll_y=_scroll_content.position.y

## --- Actions -----------------------------------------------------------------

func _slot_pressed(index: int) -> Dictionary:
	if _moved>12.0:return {"ok":true,"ignored_after_drag":true}
	var world: Node=_world.get_ref() if _world!=null else null
	if world==null:return _fail("source_refine_window_host_unavailable")
	var owned: Dictionary=_owned(world)
	var materials: Array[Dictionary]=_shown(world,owned.materials)
	if index<0 or index>=materials.size():return {"ok":true,"empty_slot":true}
	var entry: Dictionary=materials[index]
	if entry.kind!="target":
		_notice="대상 아이템을 먼저 선택하세요"
		return _restage(owned)
	_selected="" if str(entry.uid)==_selected else str(entry.uid)
	_registered=not _selected.is_empty()
	_mode="min"
	_notice=""
	return _restage(owned)

## Fx_Registration once on a new target's slots, then their Fx_Loop. A slot
## whose target stays keeps playing; an emptied one goes dark.
func _play_slots() -> void:
	var fresh: bool=_registered
	_registered=false
	if _drawn.selected==_selected and not fresh:return
	_drawn.selected=_selected
	for slot: String in FX_SLOTS:
		var player: Node=_project(P_ITEM+slot)
		if player==null:continue
		ClipRest.rest(player)
		if _selected.is_empty() or _reduced_motion():continue
		if not player.clip_finished.is_connected(_registration_done):player.clip_finished.connect(_registration_done.bind(player))
		ClipRest.play(player,"Fx_Registration" if fresh else "Fx_Loop",not fresh)

func _registration_done(clip: String, player: Node2D) -> void:
	if clip=="Fx_Registration":player.play("Fx_Loop",true)

func _reduced_motion() -> bool:
	var world: Node=_world.get_ref() if _world!=null else null
	return world!=null and bool(world.presentation_settings.get("reduced_motion",false))

func _project(suffix: String) -> Node:
	var found: Dictionary=NamedTree.locate(_scene,_last_out,suffix)
	if not found.get("ok",false):return null
	var projected: Dictionary=found.player.project_player([found.offset])
	return projected.player if projected.get("ok",false) else null

func select_target(uid: String) -> Dictionary:
	_registered=not uid.is_empty() and uid!=_selected
	_selected=uid
	_notice=""
	return _restage()

func _clear_target() -> Dictionary:
	_selected=""
	_notice=""
	return _restage()

func _set_mode(value: String) -> Dictionary:
	_mode=value
	_notice=""
	return _restage()

## The registered amount of `target` in the current mode.
func amount_of(target: Dictionary) -> int:
	if _mode.begins_with("amount:"):return clampi(int(_mode.get_slice(":",1)),int(target.get("min",0)),int(target.get("max",0)))
	return int(target.get("max" if _mode=="max" else "min",0))

## The success chance text: the table's for 최소 / 최대, the straight line
## between them for any other amount (TWILIGHT 근사).
func percent_of(target: Dictionary) -> String:
	if not _mode.begins_with("amount:"):return str(target.get("max_percent" if _mode=="max" else "min_percent",""))
	var registered: Dictionary=RULES.registration({"input":target.get("input",{})},"amount:%d" % amount_of(target))
	return RULES.percent_text(int(registered.probability)) if registered.get("ok",false) else str(target.get("min_percent",""))

## +100 / +1000: the amount grows from the current one up to the table's 최대.
func _amount_step(delta: int) -> Dictionary:
	var owned: Dictionary=_owned_now()
	var target: Dictionary=_target(owned.materials)
	if target.is_empty():
		_notice="대상 아이템을 먼저 선택하세요"
		return _restage(owned)
	return _register(target,amount_of(target)+delta,owned)

## Registers `amount` (clamped to the table's 최소 ~ 최대).
func set_amount(amount: int) -> Dictionary:
	var owned: Dictionary=_owned_now()
	var target: Dictionary=_target(owned.materials)
	return _fail("source_refine_window_target_unselected") if target.is_empty() else _register(target,amount,owned)

func _register(target: Dictionary, amount: int, owned: Dictionary) -> Dictionary:
	var value: int=clampi(amount,int(target.get("min",0)),int(target.get("max",0)))
	_mode="min" if value==int(target.get("min",0)) else ("max" if value==int(target.get("max",0)) else "amount:%d" % value)
	_notice="등록 수량 %s개 · 최소·최대 사이 확률은 TWILIGHT 근사(원본 표의 두 값 사이 직선)" % _number(value) if _mode.begins_with("amount:") else ""
	return _restage(owned)

## 직접 입력: the phone's number keyboard on a native touch LineEdit (the
## original keypad stops at 1000; amounts here run to tens of thousands).
func _amount_input() -> Dictionary:
	var target: Dictionary=_current_target()
	if target.is_empty():
		_notice="대상 아이템을 먼저 선택하세요"
		return _restage()
	var parent: Object=_parent.get_ref() if _parent!=null else null
	if not parent is Node:return _fail("source_refine_window_host_unavailable")
	if not is_instance_valid(_amount_editor):
		_amount_editor=preload("res://scripts/ui/native_touch_line_edit.gd").new()
		_amount_editor.name="RefineAmountInput"
		_amount_editor.max_length=6
		_amount_editor.virtual_keyboard_type=LineEdit.KEYBOARD_TYPE_NUMBER
		_amount_editor.self_modulate=Color(1,1,1,0)
		_amount_editor.size=Vector2(1,1)
		_amount_editor.position=Vector2(-8,-8)
		_amount_editor.text_submitted.connect(func(text: String) -> void:
			_amount_editor.release_focus()
			if text.strip_edges().is_valid_int():set_amount(int(text.strip_edges())))
		(parent as Node).add_child(_amount_editor)
	_amount_editor.text=str(amount_of(target))
	_amount_editor.grab_focus()
	_amount_editor.edit()
	return {"ok":true,"editing":true}

func _owned_now() -> Dictionary:
	var world: Node=_world.get_ref() if _world!=null else null
	var none: Array[Dictionary]=[]
	return {"snapshot":{},"materials":none} if world==null else _owned(world)

func _current_target() -> Dictionary:
	return {} if _selected.is_empty() else _target(_owned_now().materials)

func _set_tab(tab_name: String) -> Dictionary:
	if tab_name not in TABS:return _fail("source_refine_window_tab_unknown")
	_tab=tab_name
	_scroll_y=null
	return _stage()

## 기본재료 slot: the 상급 축복의 가루 the bag holds.
func _powder_info() -> Dictionary:
	var world: Node=_world.get_ref() if _world!=null else null
	if world==null:return _fail("source_refine_window_host_unavailable")
	var owned: int=int(SERVICE.powder_owned(world).total)
	_notice="%s 보유 %s개" % [_item_name(RULES.ADVANCED_BLESS_POWDER_ITEM),_number(owned)]
	return _restage()

## The locked 특수 재료 slot: this project has no special refine material.
func _special_info() -> Dictionary:
	_notice="특수 재료 슬롯이 잠겨 있습니다"
	return _restage()

func _result_preview_tree() -> RefCounted:
	if _preview_tree!=null:return _preview_tree
	var pack: RefCounted=_pack
	var installed: Dictionary=pack.manifest.get("scenes",{})
	var exact: bool=pack.manifest.get("files",{}).get(PREVIEW,{}).get("sha256")==PREVIEW_SHA
	if not exact or not installed.has_all([PREVIEW,PREVIEW_TARGET,PREVIEW_SLOT,PREVIEW_GRADE,SLOT]):
		pack=COMPLETE.open_selected(PREVIEW_INDEX)
	if pack!=null:_preview_tree=NamedTree.new(pack,MEMBER_SCOPES)
	return _preview_tree

func _preview_requested() -> Dictionary:
	if modal_input_scene()!=null:return _fail("source_refine_modal_pending")
	var world: Node=_world.get_ref() if _world!=null else null
	var parent: Node=_parent.get_ref() if _parent!=null else null
	if world==null or parent==null:return _fail("source_refine_window_host_unavailable")
	var recipe: Dictionary=ORDER.recipe(world,_selected) if not _selected.is_empty() else {}
	var target: Dictionary=recipe.get("target",{})
	var outputs: Array=recipe.get("entry",{}).get("outputs",[])
	var names: PackedStringArray=[]
	for row: Dictionary in outputs:
		names.append("+%d %s %s개" % [int(row.Enchant),_item_name(int(row.ItemClassID)),_number(int(row.Amount))])
	var notice: String="\n".join(names) if not names.is_empty() else str(recipe.get("reason","아이템을 선택해 주세요."))
	var tree: RefCounted=_result_preview_tree()
	if tree!=null:
		var mounted: Dictionary=_mount_preview(tree,target,outputs,notice)
		if mounted.get("ok",false):
			var scene: Node2D=mounted.scene
			scene.position=Vector2(600,-337.5)
			scene.z_index=151
			parent.add_child(scene)
			_preview=scene
			return {"ok":true,"presentation":"source_popup","outputs":outputs}
	# Older installations retain a readable list in the existing notice.
	_notice=notice.replace("\n",", ")
	return _restage()

func _mount_preview(tree: RefCounted, target: Dictionary, outputs: Array, notice: String) -> Dictionary:
	var out: Dictionary={}
	var reads: Dictionary={}
	var built: Dictionary=tree.scene_of(PREVIEW,{
		"Fx_Popup_LeftUp":{"exclude":true},"Fx_Popup_RightBottom":{"exclude":true},
		"Btn_Confirm":{"activate":Callable(self,"dismiss_preview")},
		"Nd_Material/Label_Notice":{"role":"source_text","text":notice,"visible":true},
		"Nd_Material/ListView/Panel_Result":{"visible":not outputs.is_empty()}},out,reads)
	if not built.get("ok",false):return built
	var root: Node2D=built.scene
	if outputs.is_empty():return built
	var targets: Dictionary=_preview_list(root,out,"Nd_Target/ListView",tree,PREVIEW,reads)
	var results: Dictionary=_preview_list(root,out,PREVIEW_LIST,tree,PREVIEW,reads)
	var target_out: Dictionary={}
	var target_row: Dictionary=tree.scene_of(PREVIEW_TARGET,{},target_out,reads)
	if targets.is_empty() or results.is_empty() or not target_row.get("ok",false):
		if target_row.get("ok",false):target_row.scene.free()
		root.free()
		return _fail("source_refine_preview_list_unavailable")
	tree.add_row(targets.content,PREVIEW_TARGET,target_row.scene,0,targets.size,0.0,reads)
	var target_list: Dictionary=_preview_list(target_row.scene,target_out,"ListView",tree,PREVIEW_TARGET,reads)
	if target_list.is_empty() or not _append_preview_slot(tree,target_list,int(target.item_class_id),int(target.enchant),0,0,1,reads):
		root.free()
		return _fail("source_refine_preview_target_unavailable")
	for index: int in range(outputs.size()):
		var row: Dictionary=outputs[index]
		if not _append_preview_slot(tree,results,int(row.ItemClassID),int(row.Enchant),int(row.Amount),index,outputs.size(),reads):
			root.free()
			return _fail("source_refine_preview_result_unavailable")
	return built

static func _preview_list(scene: Node2D, out: Dictionary, path: String, tree: RefCounted, member: String, reads: Dictionary) -> Dictionary:
	var found: Dictionary=NamedTree.locate(scene,out,path)
	if not found.get("ok",false):return {}
	var node: Node2D=found.player.source_nodes.get(found.offset)
	var content: Node2D=node.get_meta("source_list_content") if node!=null and node.has_meta("source_list_content") else null
	return {"content":content,"size":tree.list_size(out,tree.pack,member,path,reads)} if content!=null else {}

func _append_preview_slot(tree: RefCounted, list: Dictionary, item_id: int, enchant: int, amount: int, index: int, count: int, reads: Dictionary) -> bool:
	var label: String="+%d" % enchant if enchant>0 else str(amount) if amount>0 else ""
	var out: Dictionary={}
	var built: Dictionary=tree.scene_of(PREVIEW_SLOT,{
		"Panel/Sp_Effect":{"exclude":true},"Panel/Img_Effect_Line":{"exclude":true},
		PREVIEW_ICON:{"role":"source_asset_slot","visible":false},
		"Panel/CommonSlot/CommonSlot/Text_Amount":{"role":"source_text","text":label,"visible":not label.is_empty()}},out,reads)
	if not built.get("ok",false):return false
	var width: float=float(tree.row_panel(PREVIEW_SLOT,reads).size[0])
	tree.add_row(list.content,PREVIEW_SLOT,built.scene,0,list.size,0.0,reads)
	built.scene.position.x+=width*(index-float(count-1)*0.5)
	_slot_picture(built.scene,out,PREVIEW_ICON,item_id,"")
	return true

func dismiss_preview() -> Dictionary:
	if chaos!=null:return chaos.dismiss()
	if not is_instance_valid(_preview) or _preview.is_queued_for_deletion():return {"ok":true,"closed":false}
	_preview.hide()
	_preview.queue_free()
	_preview=null
	return {"ok":true,"closed":true}

func _refine_requested() -> Dictionary:
	if modal_input_scene()!=null:return _fail("source_refine_modal_pending")
	var hud: Object=_hud.get_ref() if _hud!=null else null
	if _world==null or _world.get_ref()==null or _selected.is_empty():return _fail("source_refine_window_target_unselected")
	if hud==null or not hud.has_method("confirm_source_action"):return _fail("source_refine_confirmation_unavailable")
	# A number still being typed is the amount asked about.
	if is_instance_valid(_amount_editor) and _amount_editor.has_focus():
		var typed: String=_amount_editor.text.strip_edges()
		_amount_editor.release_focus()
		if typed.is_valid_int():set_amount(int(typed))
	# What cannot run is refused with its reason, not asked about.
	var quote: Dictionary=ORDER.quote(_world.get_ref(),_selected,_mode)
	if not quote.get("ok",false):return _refused(quote)
	_ticket+=1
	var dialog: Variant=hud.call("confirm_source_action","",_text(TEXT_CONFIRM),"확인",_confirmed.bind(_ticket,_selected,_mode),true)
	return {"ok":is_instance_valid(dialog),"confirming":true}

## 확인: only the question last asked, and only for what it was asked about.
func _confirmed(_count: int, ticket: int, target: String, mode_asked: String) -> void:
	if ticket!=_ticket or not is_open():return
	_ticket+=1
	if target!=_selected or mode_asked!=_mode:
		_refused({"ok":false,"reason":"등록한 아이템이나 수량이 바뀌었습니다. 다시 시작해 주세요."})
		return
	_refine()

func _refine() -> Dictionary:
	if modal_input_scene()!=null:return _fail("source_refine_modal_pending")
	var world: Node=_world.get_ref() if _world!=null else null
	var hud: Object=_hud.get_ref() if _hud!=null else null
	if world==null or _selected.is_empty():return _fail("source_refine_window_target_unselected")
	# What could come out, for the reel (read before the target is gone).
	var others: Array=[]
	var recipe: Dictionary=ORDER.recipe(world,_selected)
	for row: Dictionary in recipe.get("entry",{}).get("outputs",[]):others.append(int(row.ItemClassID))
	var target_id: int=int(recipe.get("target",{}).get("item_class_id",0))
	if target_id>0:others.append(target_id)
	_committing=true # the page keeps its materials for the beam
	var result: Dictionary=ORDER.execute(world,_selected,_mode,_shown_order)
	_committing=false
	if result.get("ok",false):
		_notice=_text(TEXT_SUCCESS if result.get("success",false) else TEXT_FAILURE)
		if hud!=null and hud.has_method("append_log"):hud.call("append_log",_notice)
		if result.get("success",false) and not world.item_instances.has(_selected):_selected=""
		var displayed_item: int=int(result.get("output_item_class_id",0))
		if displayed_item==0:
			var returned: Dictionary=world.item_instances.get(str(result.target_physical_id),{})
			displayed_item=int(returned.get("record",{}).get("source_item_class_id",0))
		var made: String=_notice
		if result.get("success",false) and displayed_item>0:made=_made_text(recipe,displayed_item)
		var clip: String=_show_outcome(bool(result.get("success",false)),_reduced_motion(),displayed_item,others,made)
		if not clip.is_empty():
			last_result["outcome_clip"]=clip
			last_result["refine"]=result
			return last_result
		return _told(result)
	return _refused(result)

func _refused(result: Dictionary) -> Dictionary:
	_notice=str(result.get("reason","질서의 연금 실패"))
	return _told(result)

func _told(result: Dictionary) -> Dictionary:
	var hud: Object=_hud.get_ref() if _hud!=null else null
	var staged: Dictionary=_restage()
	if not staged.get("notice_visible",false) and hud!=null and hud.has_method("show_message"):hud.call("show_message",_notice)
	staged["refine"]=result
	return staged

func _show_outcome(success: bool, reduced_motion: bool, displayed_item: int, others: Array, made: String) -> String:
	if not _pack.manifest.get("scenes",{}).has(ROULETTE):return ""
	var layout: Dictionary=NamedTree.locate(_scene,_last_out,"Refine_All_Layout")
	if not layout.get("ok",false):return ""
	var host: Node2D=layout.player.source_nodes[layout.offset]
	var text: String=ItemIdentity.clean_message(made)
	var roulette:=Roulette.new()
	var spec: Dictionary={"Panel_Touch/Bt_Touch":{"activate":roulette.touch},
		"Refine_Roulette_Message":{"exclude":true},
		"Nd_ItemName/Label_Item":{"role":"source_text","text":text},
		"Btn_Confirm":{"activate":Callable(self,"_confirm_outcome")}}
	# Roulette_Stop ends (frame 385) with Item_5 in the frame: the result.
	for index: int in Roulette.REEL:
		for layer: String in ["Btn","Sp_SlotBg","Sp_Select","Text_Amount"]:spec[ROULETTE_ITEMS+"Item_%d/Common_Slot/" % index+layer]={"exclude":true}
		spec[ROULETTE_ITEMS+"Item_%d/Common_Slot/Sp_IconSample" % index]={"role":"source_asset_slot","visible":false}
	var inactive: String="Roulette_Fail_" if success else "Roulette_Success_"
	for suffix: String in ["01","02","Loop"]:spec[inactive+suffix]={"exclude":true}
	var names: Dictionary={}
	var bound: Dictionary=_tree.bind(ROULETTE,"",[],spec,names)
	var clip: String="Roulette_Success" if success else "Roulette_Fail"
	var effect:=Scene.new()
	effect._playback_clip=Roulette.START
	effect._switch_playback_clip=true
	var built: Dictionary=effect.configure_project(_pack,ALL,ROULETTE_PROJECT,bound.bindings,bound.scope)
	if not built.get("ok",false) or built.get("source")!=ROULETTE:
		effect.free()
		return ""
	var label_node: Dictionary=NamedTree.locate(effect,names,"Nd_ItemName/Label_Item")
	if not label_node.get("ok",false) or not NamedTree.locate(effect,names,"Btn_Confirm").get("ok",false):
		effect.free()
		return ""
	var label: Node2D=label_node.player.source_nodes[label_node.offset].get_meta("source_text")
	# The source auto-sized text keeps its centred anchor for the real name:
	# source_text.gd adapts every isCustomSize=0 Text to its text.
	effect.get_child(0).show()
	var reel: Array[int]=Roulette.reel(displayed_item,others)
	for index: int in reel.size():
		var drawn: bool=SourceImages.selected() and reel[index]>0 and _slot_picture(effect,names,ROULETTE_ITEMS+"Item_%d/Common_Slot/Sp_IconSample" % index,reel[index],"")
		if index==reel.size()-1:last_result["outcome_item_icon"]=drawn
	# Input coverage only. Every displayed layer is from the source result.
	var input:=Control.new()
	input.position=Vector2(-600,-337.5)
	input.size=Vector2(1200,675)
	input.mouse_filter=Control.MOUSE_FILTER_STOP
	effect.add_child(input)
	effect.move_child(input,0)
	if is_instance_valid(_amount_editor):_amount_editor.release_focus()
	effect.z_index=1
	_drawn={} # the beam and the reel use the page up
	host.get_node("SourceContentOrigin").add_child(effect)
	_outcome=effect
	_roulette=roulette
	roulette.begin(effect,names,clip,clip+"_Loop",_project(ITEM_PAGE),_cover_page,reduced_motion)
	return clip

## "+N 이름 ×수량" of the item that came out (Nd_ItemName "아이템 이름").
func _made_text(recipe: Dictionary, item_class_id: int) -> String:
	for row: Dictionary in recipe.get("entry",{}).get("outputs",[]):
		if int(row.ItemClassID)!=item_class_id:continue
		var enchant: int=int(row.get("Enchant",0))
		var amount: int=int(row.get("Amount",1))
		return ("+%d " % enchant if enchant>0 else "")+_item_name(item_class_id)+(" ×%s" % _number(amount) if amount>1 else "")
	return _item_name(item_class_id)

static func _text(row: Array) -> String:
	return "" if DEF.not_installed() else str(DEF.row(row[0],row[1]).get("Description","")).replace("\r","").strip_edges()

## The roulette takes the page over: its fields and old notice step back.
func _cover_page() -> void:
	var old_notice: Dictionary=NamedTree.locate(_scene,_last_out,P_ALL+"Label_Notice")
	if old_notice.get("ok",false):
		old_notice.player.stop()
		old_notice.player.source_nodes[old_notice.offset].hide()
	for suffix: String in RESULT_FIELDS:
		var field: Dictionary=NamedTree.locate(_scene,_last_out,P_ALL+suffix)
		if not field.get("ok",false):continue
		var node: Node2D=field.player.source_nodes[field.offset]
		if node.visible:
			node.hide()
			_covered_fields.append(node)

func _confirm_outcome() -> Dictionary:
	var effect: Node2D=outcome_input_scene()
	if effect==null or _roulette==null:return _fail("source_refine_outcome_not_ready")
	if not _roulette.settled():return _roulette.touch()
	preload("res://scripts/ui/touch_guard.gd").hold(_hud.get_ref())
	_outcome=null
	_roulette=null
	effect.hide()
	effect.queue_free()
	for node: Node2D in _covered_fields:
		if is_instance_valid(node):node.show()
	_covered_fields.clear()
	return _restage()

func _restage(owned: Dictionary={}) -> Dictionary:
	if is_instance_valid(_scroll_content):_scroll_y=_scroll_content.position.y
	return _stage(owned)

func _close_requested() -> Dictionary:
	close()
	closed.emit()
	return {"ok":true,"closed":true}

static func _number(value: int) -> String:
	var digits: String=str(absi(value))
	var grouped: String=""
	while digits.length()>3:
		grouped=","+digits.right(3)+grouped
		digits=digits.left(digits.length()-3)
	return ("-" if value<0 else "")+digits+grouped

static func _fail(code: String) -> Dictionary:
	return {"ok":false,"handled":false,"code":code}

## Btn_Help: the original HelpBox_Refine popup over the window.
func _help() -> Dictionary:
	var parent: Object=_parent.get_ref() if _parent!=null else null
	if _help_box==null:
		_help_box=HelpBox.new()
		_help_box.configure(_pack)
	if not parent is Node or not _help_box.available(HelpBox.REFINE):return _fail("source_help_box_member_missing")
	return _help_box.open(parent,HelpBox.REFINE)

## --- Double tap (presentation_skip.gd): the 연금 roulettes ---------------------

func skippable() -> bool:
	return chaos.skippable() if chaos!=null else _roulette!=null and not _roulette.settled()

func skip_presentation() -> bool:
	if chaos!=null:return chaos.skip_presentation()
	_roulette.skip()
	return true

func presentation_scene() -> Variant:
	return _scene if chaos==null else (chaos._reel if is_instance_valid(chaos._reel) and chaos._reel.visible else chaos.scene)
