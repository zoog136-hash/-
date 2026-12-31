extends RefCounted
## The original 523 item information popup (UI/ToolTip/ToolTip_CommonType.csb)
## for one tap on a bag item (user request 2026-11-20: the original client
## opens this popup instead of TWILIGHT's small name label with "◆").
## Shown: the original item name (Title/Label) in its original grade color
## (Grade.ColorID -> ColorTable), the original icon in the popup's own
## Common_Slot, and the original description (ItemClass.StoryDescID /
## UseDescID from DescData_Korean) in ListView_BasicInfo. The popup's
## acquisition, probability and deletion controls use the selected item's
## available actions. The probability flag belongs to its original ItemClass.
## A pack that admits the whole original bag tooltip (ToolTipScene's
## Inventory_ToolTip_Layout, UI/ToolTip/ToolTip_HudType_Right.csb) uses it
## instead, at its authored ToolTipScene position: the same name, values,
## description, 안전강화 label, 획득처 (ToolTip_Button/ItemDrop_On) and
## Btn_Close. Older packs that scope only its name header keep CommonType.
const NamedTree=preload("res://scripts/ui/original_ui/source_main_named_tree.gd")
const SourceImages=preload("res://scripts/ui/source523_image_assets.gd")
const NativeIcons=preload("res://scripts/ui/original_ui/source_native_icon_scenes.gd")
const IDENTITY=preload("res://scripts/ui/source523_item_identity.gd")
const GRADE=preload("res://scripts/loot/current523_item_grade.gd")
const METRICS=preload("res://scripts/ui/original_ui/source_font_metrics.gd")
const OPTIONS=preload("res://scripts/ui/original_ui/source_item_option_rows.gd")
const CLASS_FILTER=preload("res://scripts/ui/original_ui/source_class_filter.gd")
const MEMBER="UI/ToolTip/ToolTip_CommonType.csb"
const SLOT="UI/CommonUi/Common_Slot.csb"
## Common_Slot: Btn, Sp_SlotBg, Sp_IconSample only.
const MEMBER_SCOPES={SLOT:[15728,15316,15012]}
## Online / unconnected controls of the popup.
const HIDDEN: Array[String]=["Fx_Popup_LeftUp","Fx_Popup_RightBottom","SetBuff_On","SetBuff_Off","BasicInfo","Nd_Btn_Collection","Nd_Btn","Btn_Compare","ListView_SetBuff","Nd_List_Location","ND_ItemList/Text_Amount"]
const POSITION=Vector2(600.0,-337.5)
const DETAIL_MEMBER="UI/ToolTip/ToolTip_HudType_Right.csb"
## ToolTipScene Inventory_ToolTip_Layout (ProjectNode 1012) at (1008, 345).
const DETAIL_POSITION=Vector2(1008.0,-345.0)
## ItemInfo/ListView_BasicInfo (269 high, itemMargin 0) and its 20-high
## Panel_set; ToolTip_Button (the side buttons).
const DETAIL_LIST_OFFSET: int=39440
const DETAIL_BUTTONS_OFFSET: int=1640
const DETAIL_PROBABILITY_OFFSET: int=50568
const DETAIL_ROW_STEP: float=20.0
## ItemInfo/ListView_SetBuff (210x269, authored hidden) and its 20-high
## Panel_set with one Text_Desc: the 세트효과 page of the bag detail.
const DETAIL_SET_LIST_OFFSET: int=38380
## Text_Desc of a set bonus not reached yet: the same popup's ListView_BasicInfo
## text color (the authored SetBuff gold stays for the reached ones).
const SET_INACTIVE_COLOR: Array=[209,201,184]
const DETAIL_MAX_ROWS: int=13
## The Panel_set Text_Title of the bag detail (its font measures the rows),
## the width right of the value column's place in the 316-wide list, and the
## authored width of Text_Desc (further right stand the side buttons).
const DETAIL_TITLE_OFFSET: int=40928
const DETAIL_VALUE_WIDTH: float=252.0
const DETAIL_CLASS_WIDTH: float=144.0
const ROW_FONT_SIZE: int=14
## UITextData "클래스": the name of the bag detail's authored sample row
## ("클래스 / 요정/환술사").
const CLASS_TITLE_ID: int=19
## Controls that have no local owner or are handled by a different member.
const DETAIL_HIDDEN: Array[String]=["ItemInfo/ListView_SetBuff",
	"ToolTip_Button/BasicInfo","ToolTip_Button/Collection_On","ToolTip_Button/Collection_Off","ToolTip_Button/SetBuff_On","ToolTip_Button/SetBuff_Off",
	"ToolTip_Button/Enchant_Off","ToolTip_Button/Solution_Off",
	"ToolTip_Button/Repair_On","ToolTip_Button/Repair_Off","ToolTip_Button/Business_On","ToolTip_Button/Business_Off",
	"ToolTip_Button/Business_ Possible","ToolTip_Button/Business_Add","ToolTip_Button/Restraint",
	"ToolTip_Button/Registration_Off","ToolTip_Button/ItemDrop_Off",
	"ToolTip_Button/Compare_On","ToolTip_Button/Compare_Off","Icon_Set/Warehouse_On","Icon_Set/Warehouse_Off"]
## ListView_BasicInfo is 195 high; a Panel_set row is 20 plus the list's
## itemMargin 3.
const ROW_STEP: float=23.0
const MAX_ROWS: int=8
const LIST_OFFSET: int=35388
const Z_INDEX: int=165
## Labels of the bag's own use action (renewal_inventory.item_action_kind),
## spaced like the authored two-letter side buttons (강 화, 용 해, 수 리).
const USE_LABELS: Dictionary={"사용":"사 용","장착":"장 착","해제":"해 제","용해":"용 해"}
var _pack: RefCounted
var _tree: RefCounted
var _scene: Node2D
var _out: Dictionary={}
var reference: String=""
var last_result: Dictionary={}
var last_rows_problem: String=""
var _closer: Node
## The popup now shown: MEMBER, or DETAIL_MEMBER for a bag item when the
## pack has the whole bag tooltip.
var member: String=MEMBER
var _detail_available: bool=false
## The font of the bag detail's rows (null without the pack).
var _detail_font: FontFile
var _detail_probability_available: bool=false
## Each shown Panel_set row of the bag detail: [row root, its bound names].
var _row_parts: Array=[]
## source_item_drop_info: the 아이템 획득처 panel beside the bag detail.
var drop_info: RefCounted
## 세트효과 page shown instead of the basic information (ToolTip_Button
## SetBuff_On / BasicInfo toggle); reset when another item opens.
var _set_view: bool=false
var _open_args: Array=[]
## More rows than the list shows: the rows stand in the original list's own
## clip and a drag moves them. `_list_rows` holds every row, `_row_parts` the
## built ones (those further down are built when they come near).
var _list_origin: Node2D
var _list_rows: Array=[]
var _list_height: float=0.0
var _list_step: float=0.0
var _list_shift: float=0.0
var _list_scroll: float=0.0
## The popup's scene record while it is open, read once for all its rows.
var _row_reads: Dictionary={}

## The drag of a list that holds more rows than it shows. Never handles the
## event, as the outside closer.
class ListDrag extends Node:
	var popup: WeakRef
	var _held: bool=false
	func _input(event: InputEvent) -> void:
		# A touch also arrives as an emulated mouse event: one of them counts.
		if event.device==InputEvent.DEVICE_ID_EMULATION:return
		var owner: Variant=popup.get_ref() if popup!=null else null
		if owner==null or owner.get("_scene")!=get_parent():return
		if event is InputEventScreenTouch or (event is InputEventMouseButton and (event as InputEventMouseButton).button_index==MOUSE_BUTTON_LEFT):
			_held=event.pressed and owner.call("list_has_point",event.position)
		elif _held and (event is InputEventScreenDrag or event is InputEventMouseMotion):
			owner.call("drag_list",event.relative.y)

## The client's popup has no X: a tap outside its panel closes it. The tap
## is not consumed (the input is never marked handled), so the button, item or slot
## under the finger still gets it; a tap inside the panel keeps it open.
class OutsideCloser extends Node:
	var popup: WeakRef
	var panel: WeakRef
	## point -> whether a panel standing beside the popup holds it.
	var beside: Callable
	var _pressed_outside: bool=false
	func _input(event: InputEvent) -> void:
		var touch: bool=event is InputEventScreenTouch or (event is InputEventMouseButton and (event as InputEventMouseButton).button_index==MOUSE_BUTTON_LEFT)
		if not touch:return
		# An input event's position is already in the root canvas coordinates
		# the panel rect uses (the HUD's own hit tests read it the same way);
		# applying the viewport's final transform again moved every touch, so
		# a touch on the panel read as outside it.
		var outside: bool=not panel_rect().has_point((event as InputEvent).position) and not (beside.is_valid() and beside.call(event.position))
		# The press decides: the release of a touch outside the panel can be
		# taken by the world below (a tap on open ground), which left the
		# popup open after a tap outside the bag and the popup.
		if not event.pressed:return
		_pressed_outside=outside
		if outside:_close.call_deferred()
		else:_raise()
	## GUI picking follows tree order, not z: a window that rebuilt its scene
	## while this popup was open would take a press on the popup (a covered
	## 보상 받기 claimed its quest). A window drawn above the popup keeps it.
	func _raise() -> void:
		var scene: Node2D=get_parent() as Node2D
		if scene==null or scene.get_parent()==null:return
		for index: int in range(scene.get_index()+1,scene.get_parent().get_child_count()):
			var above: Node=scene.get_parent().get_child(index)
			if above is CanvasItem and (above as CanvasItem).visible and (above as CanvasItem).z_index>scene.z_index:return
		scene.move_to_front()
	## The popup's Bg panel in canvas coordinates (empty when gone).
	func panel_rect() -> Rect2:
		return node_rect(panel.get_ref() if panel!=null else null)
	## An original node's own area in canvas coordinates (empty when gone).
	static func node_rect(node: Variant) -> Rect2:
		if not is_instance_valid(node) or not node is Node2D:return Rect2()
		var size: Array=(node as Node2D).get_meta("source_size",[0,0])
		var origin: Node2D=(node as Node2D).get_node_or_null("SourceContentOrigin")
		var xf: Transform2D=(origin if origin!=null else node as Node2D).get_global_transform_with_canvas()
		return Rect2(xf*Vector2(0.0,-float(size[1])),xf.basis_xform(Vector2(float(size[0]),float(size[1])))).abs()
	func _close() -> void:
		var owner: Variant=popup.get_ref() if popup!=null else null
		# Only the popup this closer belongs to (another item may have opened since).
		if owner!=null and owner.get("_scene")==get_parent():owner.call("close")

const OUTSIDE_PANEL: String="Bg/Bg"
const DETAIL_OUTSIDE_PANEL: String="Inven_Base/Bg"

## Whether `pack` admits the whole original bag tooltip (its info list and
## side buttons), not only the name/lock header scope.
static func detail_supported(pack: RefCounted) -> bool:
	return _has_detail(_detail_tree(pack))

static func _detail_tree(pack: RefCounted) -> Dictionary:
	if pack == null or not pack.manifest.get("scenes", {}).has(DETAIL_MEMBER):
		return {}
	return pack.scene(DETAIL_MEMBER).get("nodeTree", {})

static func _has_detail(root: Dictionary) -> bool:
	return not _offset_node(root,DETAIL_LIST_OFFSET).is_empty() and not _offset_node(root,DETAIL_BUTTONS_OFFSET).is_empty()

static func _offset_node(node: Dictionary, offset: int) -> Dictionary:
	if int(node.get("_offset",-1))==offset:return node
	for child: Variant in node.get("children",[]):
		if child is Dictionary:
			var found: Dictionary=_offset_node(child,offset)
			if not found.is_empty():return found
	return {}

func configure(pack: RefCounted) -> Dictionary:
	for member: String in [MEMBER,SLOT]:
		if pack==null or not pack.manifest.get("scenes",{}).has(member):return {"ok":false,"handled":false,"code":"source_item_tooltip_member_missing","member":member}
	_pack=pack
	var detail_root := _detail_tree(pack)
	_detail_available = _has_detail(detail_root)
	_detail_probability_available = _offset_node(detail_root, DETAIL_PROBABILITY_OFFSET).get("classname") == "Button"
	var title: Dictionary=_offset_node(detail_root,DETAIL_TITLE_OFFSET)
	_detail_font=pack.font(title.options.fontResource) if title.get("options",{}).get("fontResource") is Dictionary else null
	_tree=NamedTree.new(pack,MEMBER_SCOPES)
	return {"ok":true,"configured":true,"bag_detail":_detail_available}

func is_open() -> bool:
	return is_instance_valid(_scene) and not _scene.is_queued_for_deletion()

## The original ItemClass row. An expedition reward (its record carries the
## expedition key) may be a TestItem, which IDENTITY.row() skips.
static func _item_row(item_class_id: int, record: Dictionary) -> Dictionary:
	var row: Dictionary=IDENTITY.row(item_class_id)
	return row if not row.is_empty() or not record.has("expedition_key") or IDENTITY.SOURCE.not_installed() else IDENTITY.SOURCE.row("ItemClass",item_class_id)

## The original description text of an ItemClass (StoryDescID, then
## UseDescID), with the client's CRLF line breaks.
static func description(item_class_id: int, record: Dictionary={}) -> String:
	var row: Dictionary=_item_row(item_class_id,record)
	var lines: PackedStringArray=[]
	for field: String in ["StoryDescID","UseDescID"]:
		var id: Variant=row.get(field)
		if not (id is int or id is float) or int(id)<=1:continue
		var text: String=str(IDENTITY.SOURCE.row("DescData_Korean",int(id)).get("Description","")).replace("\r\n","\n").replace("\r","\n").strip_edges()
		if not text.is_empty() and not lines.has(text):lines.append(text)
	return "\n".join(lines)

## The bag detail's category line (ItemInfo/Text_1, authored sample
## "무기 (활)"): ItemCategory.DescID, then the weapon's WeaponType.DescID
## (the record's source_weapon_type_id) or the item's single
## ItemEquipSlot -> EquipSlot.DescID when that names more than the category.
## "" when the original rows do not resolve it.
static func category_text(item_class_id: int, record: Dictionary={}) -> String:
	var row: Dictionary=_item_row(item_class_id,record) if item_class_id>0 else {}
	var category: String=_desc(IDENTITY.SOURCE.row("ItemCategory",int(row.get("CategoryID",0))).get("DescID")) if row.get("CategoryID") is float or row.get("CategoryID") is int else ""
	if category.is_empty():return ""
	var kind: String=""
	var weapon_id: Variant=record.get("source_weapon_type_id")
	if weapon_id==null:weapon_id=native_record(item_class_id).get("source_weapon_type_id")
	if (weapon_id is int or weapon_id is float) and int(weapon_id)>0:kind=_desc(IDENTITY.SOURCE.row("WeaponType",int(weapon_id)).get("DescID"))
	if kind.is_empty():
		var slots: Array=IDENTITY.SOURCE.related("ItemEquipSlot","ItemClassID",item_class_id)
		if slots.size()==1:kind=_desc(IDENTITY.SOURCE.row("EquipSlot",int(slots[0].get("EquipSlotID",0))).get("DescID"))
	return category if kind.is_empty() or kind==category else "%s (%s)" % [category,kind]

static func _desc(id: Variant) -> String:
	if not (id is int or id is float) or int(id)<=1:return ""
	return str(IDENTITY.SOURCE.row("DescData_Korean",int(id)).get("Description","")).strip_edges()

## Basic values of an equipment record (the game's own record fields, which
## come from the original ItemBonus rows): [[title, value], ...].
static func stat_rows(record: Dictionary) -> Array:
	var rows: Array=[]
	if record.has("small_damage") or record.has("large_damage"):rows.append(["대미지","%d / %d" % [int(record.get("small_damage",0)),int(record.get("large_damage",0))]])
	for pair: Array in [["def","AC","%d"],["hit","명중","+%d"],["additionalDamage","추가 대미지","+%d"],["hpFlat","최대 HP","+%d"],["mpFlat","최대 MP","+%d"],["mr","마법 방어","+%d"],["strFlat","STR","+%d"],["dexFlat","DEX","+%d"],["conFlat","CON","+%d"],["intFlat","INT","+%d"],["wisFlat","WIS","+%d"],["damage_reduction","대미지 리덕션","+%d"]]:
		var value: Variant=record.get(pair[0])
		if (value is int or value is float) and int(value)!=0:rows.append([pair[1],str(pair[2]) % int(value)])
	return rows

# Flat rank bonuses have already been normalized by the equipment model.
# These six keep their original integral Value. Resolve the pinned view's
# actual display name and prefix, including the distinct evasion signs.
const FLAT_RANK_TYPES: Dictionary={
	"pvp_damage_reduction":301,"pvp_melee_damage":311,"pvp_ranged_damage":341,
	"pvp_magic_damage":351,"ranged_evasion_ignore":3752,"melee_evasion_ignore":4052}

static func accessory_rows(stats: Dictionary) -> Array:
	var rows: Array = []
	for key: String in stats:
		var value: float = float(stats[key])
		if is_zero_approx(value): continue
		if FLAT_RANK_TYPES.has(key):
			var original:=OPTIONS.line_of({"BonusTypeID":FLAT_RANK_TYPES[key],"Value":value})
			if not original.is_empty():rows.append([original.name,original.value])
			continue
		var label: String = TwilightOriginalEnhancement.stat_label(key)
		var percent: bool = label.ends_with("(%)") or key in ["potion_heal_pct", "xp_pct", "ain_saving_pct", "potion_cooldown_pct", "stun_resistance"]
		if label.ends_with("(%)"): label = label.trim_suffix("(%)")
		var text: String = "%+.2f" % value if not is_equal_approx(value, roundf(value)) else "%+d" % int(value)
		if key == "defense":
			label = "AC"
			text = "%+d" % -int(value)
		rows.append([label, text + ("%" if percent else "")])
	return rows

static func stats(record: Dictionary) -> String:
	var lines: PackedStringArray=[]
	for row: Array in stat_rows(record):lines.append("%s %s" % [row[0],row[1]])
	return "\n".join(lines)

## The bag detail's first row: the classes an equipment is limited to (its
## ItemClassLimit rows, Class.DescID names, "/" as in the authored sample).
## Without a limit, or with every class listed, there is no row. Names that do
## not fit in the authored Text_Desc continue in further rows. The third
## entry marks them: they keep the authored place beside "클래스".
static func class_rows(item_class_id: int, font: FontFile=null) -> Array:
	var ids: Array=CLASS_FILTER.classes_of(item_class_id)
	if ids.is_empty() or ids.size()>=CLASS_FILTER.CLASSES.JOB_NAMES.size() or IDENTITY.SOURCE.related("ItemEquipSlot","ItemClassID",item_class_id).is_empty():return []
	var heading: String=str(IDENTITY.SOURCE.row("UITextData_Korean",CLASS_TITLE_ID).get("Description",""))
	if heading.is_empty():return []
	var rows: Array=[]
	var line: String=""
	for id: Variant in ids:
		var name: String=_desc(IDENTITY.SOURCE.row("Class",int(id)).get("DescID"))
		if name.is_empty():return []
		if not line.is_empty() and font!=null and METRICS.width(font,line+"/"+name+"/",ROW_FONT_SIZE)>DETAIL_CLASS_WIDTH:
			rows.append(["",line+"/",true])
			line=name
		else:line=name if line.is_empty() else line+"/"+name
	rows.append(["",line,true])
	rows[0][0]=heading
	return rows

## Description lines for the popup's rows (at most `width` characters each,
## and with `font` no wider than the value column).
static func text_rows(text: String, width: int=20, font: FontFile=null) -> Array:
	var rows: Array=[]
	for paragraph: String in text.split("\n",false):
		var line: String=""
		for word: String in paragraph.strip_edges().split(" ",false):
			if not line.is_empty() and ((line+" "+word).length()>width or (font!=null and METRICS.width(font,line+" "+word,ROW_FONT_SIZE)>DETAIL_VALUE_WIDTH)):
				rows.append(["",line]);line=word
			else:line=word if line.is_empty() else line+" "+word
		if not line.is_empty():rows.append(["",line])
	return rows

## The game record of an original ItemClass (the drop definitions' native
## record) for its values, or {}.
static func native_record(item_class_id: int) -> Dictionary:
	if item_class_id<=0:return {}
	var drops: Script=load("res://scripts/loot/patch523_monster_drops.gd")
	var definition: Variant=drops.call("definition_id",str(item_class_id))
	return definition.get("native_record",{}) if definition is Dictionary else {}

## 세트효과 rows of an original ItemClass (user report "세트 아이템 옵션도
## 없다": the bag detail hid its SetBuff page). Original rows only: each
## ItemForItemSet set of the item (test sets left out), its ItemSet name
## (DescID), the distinct worn members against the highest CompletionDegree,
## then every ItemSetBonus line by CompletionDegree through the tooltip's own
## UIBonusTypeView names and prefixes (OPTIONS.line_of). The "n세트:" line
## form and the worn count wording are TWILIGHT formatting (the 523 tables
## hold no format string for them). `worn`: equipped ItemClass IDs -> true.
## [[text, reached], ...]; [] when the item is in no set.
static func set_rows(item_class_id: int, worn: Dictionary={}) -> Array:
	var rows: Array=[]
	if item_class_id<=0:return rows
	var SOURCE: Script=IDENTITY.SOURCE
	for link: Dictionary in SOURCE.related("ItemForItemSet","ItemClassID",item_class_id):
		var set_id: int=int(link.get("ItemSetID",0))
		var definition: Dictionary=SOURCE.row("ItemSet",set_id)
		if definition.is_empty() or str(definition.get("Name","")).contains("[테스트]"):continue
		var count: int=0
		for member: Dictionary in SOURCE.related("ItemForItemSet","ItemSetID",set_id):
			var member_id: int=int(member.get("ItemClassID",0))
			if worn.has(member_id) and IDENTITY.row(member_id).get("TestItem")!=true:count+=1
		var bonuses: Array=SOURCE.related("ItemSetBonus","ItemSetID",set_id)
		bonuses.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a.get("CompletionDegree",0))<int(b.get("CompletionDegree",0)) or (int(a.get("CompletionDegree",0))==int(b.get("CompletionDegree",0)) and int(a.get("ID",0))<int(b.get("ID",0))))
		var lines: Array=[]
		var full: int=0
		for bonus_link: Dictionary in bonuses:
			var degree: int=int(bonus_link.get("CompletionDegree",0))
			var line: Dictionary=OPTIONS.line_of(SOURCE.row("Bonus",int(bonus_link.get("BonusID",0))))
			if degree<=0 or line.is_empty():continue
			full=maxi(full,degree)
			lines.append(["%d세트: %s %s" % [degree,str(line.name),str(line.value)],count>=degree])
		if lines.is_empty():continue
		var name: String=_desc(definition.get("DescID"))
		rows.append(["%s (착용 %d/%d)" % [name if not name.is_empty() else str(definition.get("Name","")),count,full],count>0])
		rows.append_array(lines)
	return rows

## Equipped original ItemClass IDs of the HUD's world ({} without one).
static func worn_item_classes(hud: Node) -> Dictionary:
	var worn: Dictionary={}
	var world: Node=hud.get_parent() if is_instance_valid(hud) else null
	if world==null or not world.get("equipped_items") is Dictionary:return worn
	for value: Variant in (world.equipped_items as Dictionary).values():
		if not value is Dictionary:continue
		var physical: Variant=world.item_instances.get(str(value.get("instance_id",""))) if world.get("item_instances") is Dictionary else null
		var record: Variant=physical.get("record") if physical is Dictionary else value.get("record")
		var id: Variant=record.get("source_item_class_id") if record is Dictionary else null
		if (id is int or id is float) and int(id)>0:worn[int(id)]=true
	return worn

func _toggle_set_view() -> Dictionary:
	if not is_open() or _open_args.is_empty():return {"ok":false}
	_set_view=not _set_view
	var result: Dictionary=callv("open",_open_args.duplicate())
	return {"ok":result.get("ok",false),"set_view":_set_view}

## Opens the popup for a bag entry. `title` is the shown name (enhancement
## prefix and blessing included), `item_class_id` its original ItemClass.
## `bag_item`: the selected bag entry (the original bag tooltip when admitted).
func open(parent: Node, item_reference: String, title: String, item_class_id: int, grade_id: int, record: Dictionary={}, actions: Dictionary={}, hud: Node=null, bag_item: bool=false) -> Dictionary:
	if not is_instance_valid(parent) or title.is_empty():return {"ok":false,"handled":false,"code":"source_item_tooltip_input_invalid"}
	# The bag detail has a separate acquisition button. The older common
	# popup shares one position between acquisition and probability.
	var probability: Callable = actions.get("probability", Callable())
	var detail: bool = bag_item and _detail_available and (not probability.is_valid() or _detail_probability_available)
	var shown: String=DETAIL_MEMBER if detail else MEMBER
	var spec: Dictionary={}
	for name: String in (DETAIL_HIDDEN if detail else HIDDEN):spec[name]={"exclude":true}
	var callbacks: Dictionary = {"Del":actions.get("delete", Callable()), "Probability":probability}
	if not detail:
		callbacks["Detail"]=actions.get("acquisition",Callable())
	# Detail and Probability occupy the same authored button position.
	# An eligible bag uses Probability in that slot.
	if (callbacks.get("Probability",Callable()) as Callable).is_valid():callbacks.erase("Detail")
	var safe_level: int=int(actions.get("safe_level",-1))
	if safe_level<0 and not callbacks.values().any(func(action: Callable) -> bool: return action.is_valid()):spec["Icon_Set"]={"exclude":true}
	else:
		for group: String in ["Business","Del","Warehouse","Probability","Detail"]:
			var action: Callable=callbacks.get(group,Callable())
			spec["Icon_Set/"+group+"_Off"]={"exclude":true}
			if action.is_valid():
				spec["Icon_Set/"+group+"_On"]={"visible":true}
				var button_path: String = "Icon_Set/" + group + "_On/Btn_Icon"
				spec[button_path] = {"activate":action,"touch_enabled":true}
				if detail and group in ["Del", "Probability"]:
					spec[button_path]["enabled_variants_only"] = true
			else:spec["Icon_Set/"+group+"_On"]={"exclude":true}
		# 안전강화 is a label and original state image, with no Button in the
		# CSB. Use the same normal-scroll source rule as the actual forge.
		spec["Icon_Set/Enchant_On"]={"visible":true} if safe_level>0 else {"exclude":true}
		spec["Icon_Set/Enchant_Off"]={"visible":true} if safe_level==0 else {"exclude":true}
		if safe_level>0:spec["Icon_Set/Enchant_On/Text_Enchant"]={"role":"source_text","text":"+%d" % safe_level}
	if not detail:spec["ItemInfo/Img_Title"]={"visible":false}
	# The bag detail's top-left line is the original category (no icon node
	# in ToolTip_HudType_Right); hidden only when the rows do not resolve it.
	var category: String=category_text(item_class_id,record) if detail else ""
	spec["ItemInfo/Text_1"]={"role":"source_text","text":category} if not category.is_empty() else {"visible":false}
	spec["ItemInfo/Text_1_0"]={"visible":false}
	if not detail:
		# Nd_Btn's authored stack (Registration_On +88, ItemDrop_On +44):
		# 등록, and the bag's 퀵슬롯 shortcut on the unused 획득처 face (the
		# common popup's acquisition is Icon_Set/Detail_On), like the bag
		# detail's 퀵슬롯 on its unused 비 교 face.
		var register: Callable=actions.get("registration",Callable())
		var quick_common: Callable=actions.get("quickslot",Callable())
		if register.is_valid() or quick_common.is_valid():
			spec["Nd_Btn"]={"visible":true}
			for group: String in ["Registration_Off","ItemDrop_Off"]:
				spec["Nd_Btn/"+group]={"exclude":true}
			if register.is_valid():
				spec["Nd_Btn/Registration_On"]={"visible":true}
				spec["Nd_Btn/Registration_On/Button"]={"activate":register,"touch_enabled":true}
				spec["Nd_Btn/Registration_On/Label_Num"]={"visible":false}
			else:spec["Nd_Btn/Registration_On"]={"exclude":true}
			if quick_common.is_valid():
				spec["Nd_Btn/ItemDrop_On"]={"visible":true}
				spec["Nd_Btn/ItemDrop_On/Icon"]={"exclude":true}
				spec["Nd_Btn/ItemDrop_On/Label"]={"role":"source_text","text":"퀵슬롯"}
				spec["Nd_Btn/ItemDrop_On/Button"]={"activate":quick_common,"touch_enabled":true}
			else:spec["Nd_Btn/ItemDrop_On"]={"exclude":true}
	if item_reference!=reference or not detail:_set_view=false
	var set_lines: Array=set_rows(item_class_id,worn_item_classes(hud)) if detail else []
	if set_lines.is_empty():_set_view=false
	_open_args=[parent,item_reference,title,item_class_id,grade_id,record,actions,hud,bag_item]
	if detail:
		var lock_action: Callable = actions.get("lock", Callable())
		var locked: bool = actions.get("locked", false) == true
		for state: String in ["Nd_Unlock", "Nd_Lock"]:
			var lock_path := "ItemInfo/" + state
			if lock_action.is_valid():
				spec[lock_path] = {"visible":(state == "Nd_Lock") == locked}
				spec[lock_path + "/Btn_Lock"] = {"activate":lock_action}
			else:
				spec[lock_path] = {"exclude":true}
		# 획득처 (ItemDrop_On) is the same acquisition action as Detail_On.
		var acquisition: Callable=actions.get("acquisition",Callable())
		if acquisition.is_valid():spec["ToolTip_Button/ItemDrop_On/Button"]={"activate":acquisition}
		else:spec["ToolTip_Button/ItemDrop_On"]={"exclude":true}
		var craft: Callable=actions.get("craft",Callable())
		var collection: Callable=actions.get("collection",Callable())
		var registration_action: Callable=actions.get("registration",Callable())
		# A set item's bottom face is the original 세트효과 (SetBuff_On) or,
		# on its set page, 기본정보 (BasicInfo) back. The 제작 shortcut then
		# takes the registration face when that is free (or on the set page),
		# and 컬렉션 the registration face (등록 and 컬렉션 never both apply).
		var set_face: bool=not set_lines.is_empty()
		var craft_on_registration: bool=set_face and craft.is_valid() and (_set_view or not (collection.is_valid() or registration_action.is_valid()))
		if set_face:
			var face: String="ToolTip_Button/BasicInfo" if _set_view else "ToolTip_Button/SetBuff_On"
			spec[face]={"visible":true}
			spec[face+"/Button"]={"activate":Callable(self,"_toggle_set_view")}
			craft=Callable()
		if craft.is_valid():
			# TWILIGHT shortcut on the original generic button face. The authored
			# BasicInfo icon describes a different action and stays out.
			var path: String="ToolTip_Button/BasicInfo"
			spec[path]={"visible":true}
			spec[path+"/Icon"]={"exclude":true}
			spec[path+"/Label"]={"role":"source_text","text":"제작"}
			spec[path+"/Button"]={"activate":craft}
		# 퀵슬롯 등록 (user 2026-12-06 "큇슬롯에 안올라가는거"): every held bag
		# item. TWILIGHT shortcut on the unused authored 비 교 button face,
		# its icon left out like 제작 above.
		var quick: Callable=actions.get("quickslot",Callable())
		if quick.is_valid():
			var quick_path: String="ToolTip_Button/Compare_On"
			spec[quick_path]={"visible":true}
			spec[quick_path+"/Icon"]={"exclude":true}
			spec[quick_path+"/Label"]={"role":"source_text","text":"퀵슬롯"}
			spec[quick_path+"/Button"]={"activate":quick}
		# 사용 / 장착 / 해제 (user 2026-12-07 "아이템 상세 ui 누락된버튼"): the
		# bag's own use of the item, on the unused 수 리 face (no durability
		# in TWILIGHT), its icon left out like 제작 above.
		var use: Callable=actions.get("use",Callable())
		if use.is_valid():
			var use_path: String="ToolTip_Button/Repair_On"
			spec[use_path]={"visible":true}
			spec[use_path+"/Icon"]={"exclude":true}
			spec[use_path+"/Label"]={"role":"source_text","text":USE_LABELS.get(str(actions.get("use_kind","사용")),"사 용")}
			spec[use_path+"/Button"]={"activate":use}
		# Collection_On and the 제작 face share one authored position
		# (BasicInfo, 109.92/-131.24). With both, the registration face
		# (등록 and 컬렉션 never both apply) shows 컬렉션 instead of covering 제작.
		var collection_on_registration: bool=collection.is_valid() and (craft.is_valid() or set_face)
		if craft_on_registration:collection=Callable()
		if collection.is_valid() and not collection_on_registration:
			spec["ToolTip_Button/Collection_On"]={"visible":true}
			spec["ToolTip_Button/Collection_On/Button"]={"activate":collection}
		for group: Array in [["Enchant","enhance"],["Solution","dissolve"],["Registration","registration"]]:
			var action: Callable = actions.get(group[1],Callable())
			var path: String = "ToolTip_Button/"+group[0]+"_On"
			if group[0]=="Registration" and craft_on_registration:
				action=actions.get("craft",Callable())
				spec[path+"/Icon"]={"exclude":true}
				spec[path+"/Label"]={"role":"source_text","text":"제작"}
			elif group[0]=="Registration" and collection_on_registration:
				action=collection
				spec[path+"/Icon"]={"exclude":true}
				spec[path+"/Label"]={"role":"source_text","text":"컬렉션"}
			if action.is_valid():spec[path+"/Button"]={"activate":action}
			else:spec[path]={"exclude":true}
		# The baked preview number is an editor sample. The native collection
		# window supplies the matching saved registration state when opened.
		spec["ToolTip_Button/Registration_On/Label_Num"]={"visible":false}
		spec["Btn_Close"]={"activate":Callable(self,"_close_pressed")}
	var title_spec: Dictionary={"role":"source_text","text":title}
	var color: Dictionary=GRADE.color_info({"source_grade_id":grade_id}) if grade_id>0 else {}
	if color.get("ok",false):
		var tint: Color=color.color
		title_spec["color"]=[int(round(tint.r*255.0)),int(round(tint.g*255.0)),int(round(tint.b*255.0))]
	spec["Title/Label"]=title_spec
	# The original tooltip's option lines (UIBonusTypeView names, prefixes,
	# units and order) when the definitions resolve them; the record's own
	# values otherwise.
	var values: Array=OPTIONS.rows(item_class_id)
	if values.is_empty():values=stat_rows(record)
	if values.is_empty():values=stat_rows(native_record(item_class_id))
	var story: String=description(item_class_id,record) if item_class_id>0 else ""
	var enhancements: Array = []
	for group: String in ["blessing_bonus","equipment_enhancement"]:
		var prefix: String="축복 " if group=="blessing_bonus" else "강화 "
		for line: Array in accessory_rows(actions.get(group,{})):
			enhancements.append([prefix+str(line[0]),line[1]])
	enhancements.append_array(accessory_rows(actions.get("accessory_enhancement", {})))
	var invokes: String = str(actions.get("accessory_invoke_text", ""))
	var font: FontFile=_detail_font if detail else null
	var classes: Array=class_rows(item_class_id,font) if detail else []
	var rows: Array = classes + enhancements + values + text_rows(invokes, 28 if detail else 20, font) + text_rows(story, 28 if detail else 20, font)
	if not detail:rows=rows.slice(0,MAX_ROWS)
	var set_page: Array=set_lines if _set_view else []
	var keep_scroll: float=_list_scroll if is_open() and item_reference==reference and _list_rows==(set_page if _set_view else rows) else 0.0
	if _set_view:
		spec["ItemInfo/ListView_BasicInfo"]={"visible":false}
		spec["ItemInfo/ListView_SetBuff"]={"visible":true}
		spec["ListView_SetBuff/Panel_set/Text_Desc"]=_set_text(set_page[0])
	var body: String=story
	spec["ListView_BasicInfo/Panel_set/Text_Compare"]={"visible":false}
	spec["ListView_BasicInfo/Panel_set"]={"visible":not rows.is_empty()}
	spec["ListView_BasicInfo/Panel_set/Text_Title"]={"role":"source_text","text":str(rows[0][0]) if not rows.is_empty() else ""}
	spec["ListView_BasicInfo/Panel_set/Text_Desc"]={"role":"source_text","text":str(rows[0][1]) if not rows.is_empty() else ""}
	if not detail:spec["ND_ItemList/Slot/Sp_IconSample"]={"role":"source_asset_slot","visible":false}
	var out: Dictionary={}
	var built: Dictionary=_tree.scene_of(shown,spec,out)
	if not built.get("ok",false):
		if detail and probability.is_valid():
			var fallback: Dictionary = open(parent,item_reference,title,item_class_id,grade_id,record,actions,hud,false)
			fallback["detail_problem"] = built.get("code", built.get("error", ""))
			return fallback
		last_result=built
		return built
	close()
	member=shown
	var next: Node2D=built.scene
	next.position=DETAIL_POSITION if detail else POSITION
	next.z_index=Z_INDEX
	parent.add_child(next)
	_scene=next
	_out=out
	reference=item_reference
	_row_parts=[[_scene,_out]] if (not set_page.is_empty() if _set_view else not rows.is_empty()) else []
	var shown_rows: Array=set_page if _set_view else rows
	# One row more than the list shows whole: its cut edge is in view.
	var extra: int=_add_page_rows(shown_rows,1,DETAIL_MAX_ROWS+1 if detail else MAX_ROWS)
	# Both popups: CommonType's Text_Title is 92 wide, the bag detail's 60.
	var column: Dictionary=_align_value_column(rows) if not _set_view else {}
	if detail:_center_registration_label()
	if detail and shown_rows.size()>DETAIL_MAX_ROWS:_open_list(shown_rows,float(column.get("shift",0.0)),keep_scroll)
	var picture: bool=false
	if item_class_id>0 and not detail:
		var located: Dictionary=NamedTree.locate(_scene,_out,"ND_ItemList/Slot/Sp_IconSample")
		# An item this game reads as an ordinary one keeps its picture although
		# the original row says TestItem (APPROX_TEST_ITEMS, expedition rewards).
		var info: Dictionary=SourceImages.describe_item_class(item_class_id,title) if _item_row(item_class_id,record).is_empty() else SourceImages.describe_granted_item(item_class_id,title)
		if located.get("ok",false):
			picture=NativeIcons.show_item(located.player,located.offset,info,hud)
	var closer: bool=_attach_outside_closer()
	last_result={"ok":true,"handled":true,"outside_close":closer,"member":member,"reference":item_reference,"title":title,"item_class_id":item_class_id,"grade_color":color.get("hex",""),"description":body,"rows":rows,"extra_rows":extra,"rows_problem":last_rows_problem,"picture":picture,"category":category,"value_column":column,"set_rows":set_lines,"set_view":_set_view,"scrolls":_list_origin!=null}
	return last_result

func _attach_outside_closer() -> bool:
	var located: Dictionary=NamedTree.locate(_scene,_out,DETAIL_OUTSIDE_PANEL if member==DETAIL_MEMBER else OUTSIDE_PANEL)
	if not located.get("ok",false):return false
	var node: Variant=located.player.source_nodes.get(located.offset)
	if not node is Node2D:return false
	var closer:=OutsideCloser.new()
	closer.name="ItemTooltipOutsideClose"
	closer.popup=weakref(self)
	closer.panel=weakref(node)
	_scene.add_child(closer)
	_closer=closer
	return true

func blocks_point(point: Vector2) -> bool:
	return is_open() and is_instance_valid(_closer) and (_closer.panel_rect().has_point(point) or (drop_info!=null and drop_info.blocks_point(point)))

## The bag detail's 획득처: its original panel beside it, a second press
## closes it. Not handled when the panel cannot show the item's sources.
func toggle_drop_info(item_class_id: int, hud: Node) -> Dictionary:
	if drop_info==null:drop_info=(load("res://scripts/ui/original_ui/source_item_drop_info.gd") as Script).new()
	elif drop_info.is_open():
		drop_info.close()
		return {"ok":true,"handled":true,"closed":true}
	return drop_info.open(self,item_class_id,hud)

func drop_info_is_open() -> bool:
	return is_open() and drop_info!=null and drop_info.is_open()

## Whether one of the popup's own touchable original buttons is at `point`.
func button_at(point: Vector2) -> bool:
	if not is_open() or not is_instance_valid(_scene):return false
	return _button_at(_scene,point)

static func _button_at(node: Node, point: Vector2) -> bool:
	if node is CanvasItem and not (node as CanvasItem).is_visible_in_tree():return false
	if node.has_method("handle_native_touch") and node.has_method("_hit_viewport") and node.call("_input_available") and node.call("_hit_viewport",point):return true
	for child: Node in node.get_children():
		if _button_at(child,point):return true
	return false

## Rows `from` up to (not with) `to` of the shown page; how many were built.
func _add_page_rows(rows: Array, from: int, to: int) -> int:
	return _add_set_rows(rows.slice(from,to),from) if _set_view else _add_rows(rows.slice(from,to),from)

## 등록 is authored above its count "(12)"; without the count its label stands
## like the other side buttons' one label: 1 px above the button's middle.
func _center_registration_label() -> void:
	var button: Dictionary=NamedTree.locate(_scene,_out,"ToolTip_Button/Registration_On/Button")
	var label: Dictionary=NamedTree.locate(_scene,_out,"ToolTip_Button/Registration_On/Label")
	if not button.get("ok",false) or not label.get("ok",false):return
	var face: Variant=button.player.source_nodes.get(button.offset)
	var text: Variant=label.player.source_nodes.get(label.offset)
	if face is Node2D and text is Node2D:text.position.y=face.position.y-1.0

## Puts the built rows into the original list's own clip, so that a drag can
## move them.
func _open_list(rows: Array, shift: float, scroll: float) -> void:
	var list: Node2D=_row_node(_row_parts[0],"ListView_SetBuff" if _set_view else "ListView_BasicInfo") if not _row_parts.is_empty() else null
	var clip: Control=list.find_child("SourceClipRect",true,false) as Control if list!=null else null
	if clip==null:return
	_list_origin=clip.get_node("SourceClippedOrigin")
	_list_rows=rows
	_list_height=clip.size.y
	_list_step=DETAIL_ROW_STEP
	_list_shift=shift
	for index: int in range(1,_row_parts.size()):_into_list(index)
	_scroll_list(scroll)
	var drag:=ListDrag.new()
	drag.name="ItemTooltipListDrag"
	drag.popup=weakref(self)
	_scene.add_child(drag)

func _into_list(index: int) -> void:
	var panel: Node2D=_row_node(_row_parts[index],"ListView_SetBuff/Panel_set" if _set_view else "ListView_BasicInfo/Panel_set")
	if panel==null:return
	panel.reparent(_list_origin,false)
	panel.position.y+=_list_step*float(index)
	(_row_parts[index][0] as Node2D).position=Vector2.ZERO

func list_has_point(point: Vector2) -> bool:
	if not is_open() or not is_instance_valid(_list_origin) or button_at(point):return false
	var clip: Control=_list_origin.get_parent()
	return Rect2(Vector2.ZERO,clip.size).has_point(clip.get_global_transform_with_canvas().affine_inverse()*point)

## A finger's move of `delta` canvas pixels; up shows the rows below.
func drag_list(delta: float) -> void:
	if not is_open() or not is_instance_valid(_list_origin):return
	var scale: float=absf((_list_origin.get_parent() as Control).get_global_transform_with_canvas().get_scale().y)
	if scale>0.0:_scroll_list(_list_scroll-delta/scale)

func _scroll_list(scroll: float) -> void:
	_list_scroll=clampf(scroll,0.0,maxf(0.0,_list_step*float(_list_rows.size())-_list_height))
	var wanted: int=mini(_list_rows.size(),ceili((_list_scroll+_list_height)/_list_step)+1)
	while _row_parts.size()<wanted:
		var index: int=_row_parts.size()
		if _add_page_rows(_list_rows,index,index+1)==0:break
		if not _set_view and _is_value_row(_list_rows[index]):_row_label(_row_parts[index],"ListView_BasicInfo/Panel_set/Text_Desc").position.x+=_list_shift
		_into_list(index)
	_list_origin.position.y=(_list_origin.get_parent() as Control).size.y-_list_scroll

## Further rows: the same original Panel_set (its own Text_Title/Text_Desc),
## stacked under the first one with the list's item margin.
func _add_rows(rows: Array, first: int=1) -> int:
	if rows.is_empty() or not is_open():return 0
	# Each further row is the original ListView_BasicInfo with its Panel_set
	# (same member, same coordinates) moved down by one list step.
	var detail: bool=member==DETAIL_MEMBER
	var row_tree: RefCounted=NamedTree.new(_pack,{member:[DETAIL_LIST_OFFSET if detail else LIST_OFFSET]},true)
	var added: int=0
	for index: int in rows.size():
		var out: Dictionary={}
		var built: Dictionary=row_tree.scene_of(member,{"ListView_BasicInfo/Panel_set/Text_Compare":{"visible":false},"ListView_BasicInfo/Panel_set/Text_Title":{"role":"source_text","text":str(rows[index][0])},"ListView_BasicInfo/Panel_set/Text_Desc":{"role":"source_text","text":str(rows[index][1])}},out,_row_reads)
		if not built.get("ok",false):
			last_rows_problem=str(built.get("error",built.get("code","")))+str(built.get("details",""))
			break
		var row: Node2D=built.scene
		_scene.add_child(row)
		_row_parts.append([row,out])
		row.position=Vector2(0.0,(DETAIL_ROW_STEP if detail else ROW_STEP)*float(first+index))
		added+=1
	return added

static func _set_text(row: Array) -> Dictionary:
	var spec: Dictionary={"role":"source_text","text":str(row[0])}
	if not bool(row[1]):spec["color"]=SET_INACTIVE_COLOR
	return spec

## Further 세트효과 rows: the original ListView_SetBuff Panel_set, stacked
## like the basic rows.
func _add_set_rows(rows: Array, first: int=1) -> int:
	if rows.is_empty() or not is_open():return 0
	# The row tree starts at ListView_SetBuff itself: its rule has no ItemInfo.
	var row_tree: RefCounted=NamedTree.new(_pack,{member:[DETAIL_SET_LIST_OFFSET]},true)
	var added: int=0
	for index: int in rows.size():
		var out: Dictionary={}
		var built: Dictionary=row_tree.scene_of(member,{"ListView_SetBuff":{"visible":true},"ListView_SetBuff/Panel_set/Text_Desc":_set_text(rows[index])},out,_row_reads)
		if not built.get("ok",false):
			last_rows_problem=str(built.get("error",built.get("code","")))+str(built.get("details",""))
			break
		var row: Node2D=built.scene
		_scene.add_child(row)
		_row_parts.append([row,out])
		row.position=Vector2(0.0,DETAIL_ROW_STEP*float(first+index))
		added+=1
	return added

## The bag detail's Panel_set Text_Title is authored 60 wide (the sample
## "클래스") with Text_Desc 3 px after it (CommonType: 92 wide, 6.5 px). Longer original stat names ("추가 대미지",
## "대미지 리덕션", "원거리 명중") are wider at font_B 14 and drew over
## their values. The value column of the named rows moves right by the
## widest name's overflow, measured with the client's own Cocos metrics, so
## every value stays one aligned column after the authored gap. Description
## rows (no name) keep the authored place.
func _align_value_column(rows: Array) -> Dictionary:
	var labels: Array=[]
	var font: FontFile=null
	var font_size: int=0
	var widest: float=0.0
	var authored: float=-1.0
	for index: int in mini(rows.size(),_row_parts.size()):
		if not _is_value_row(rows[index]):continue
		var title: Node2D=_row_label(_row_parts[index],"ListView_BasicInfo/Panel_set/Text_Title")
		var value: Node2D=_row_label(_row_parts[index],"ListView_BasicInfo/Panel_set/Text_Desc")
		if title==null or value==null:continue
		if authored<0.0:
			authored=float(title.original_options.widgetOptions.size[0])
			font=title.original_font
			font_size=int(title.original_options.fontSize)
		labels.append(value)
	# Every named row counts, those of a long list not built yet too.
	for row: Array in rows:
		if font!=null and _is_value_row(row):widest=maxf(widest,METRICS.width(font,str(row[0]),font_size))
	var shift: float=maxf(0.0,ceilf(widest-authored)) if authored>=0.0 else 0.0
	for value: Node2D in labels:value.position.x+=shift
	return {"title_width":authored,"widest":widest,"shift":shift,"rows":labels.size()}

## A row whose value stands in the moved value column: a named one, but not
## the class names.
static func _is_value_row(row: Array) -> bool:
	return not str(row[0]).is_empty() and row.size()<3

static func _row_node(part: Array, suffix: String) -> Node2D:
	var located: Dictionary=NamedTree.locate(part[0],part[1],suffix)
	return located.player.source_nodes.get(located.offset) as Node2D if located.get("ok",false) else null

static func _row_label(part: Array, suffix: String) -> Node2D:
	var owner: Node=_row_node(part,suffix)
	var label: Variant=owner.get_meta("source_text") if is_instance_valid(owner) and owner.has_meta("source_text") else null
	return label as Node2D if label is Node2D and is_instance_valid(label) else null

func _close_pressed() -> Dictionary:
	close()
	return {"ok":true,"closed":true}

func close() -> void:
	var previous: Node2D=_scene
	_scene=null
	_closer=null
	_out={}
	_row_parts=[]
	_list_origin=null
	_list_rows=[]
	_list_scroll=0.0
	_row_reads={}
	reference=""
	if is_instance_valid(previous) and not previous.is_queued_for_deletion():
		previous.hide()
		previous.queue_free()
