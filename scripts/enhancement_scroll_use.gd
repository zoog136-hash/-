extends RefCounted
## Order and grouping of 강화 주문서 (NC 2023-03-22 patch note).
## List order, 단일 and 다중: 이벤트 > 각인 > 비각인, then the nearer deletion
## first; 속성 scrolls 지령 > 수령 > 화령 > 풍령.
## 일괄 사용: every held scroll of the same use, whatever its 이벤트 / 각인 /
## 비각인. The note says only that 속성 and 삭제 시간 decide which goes first;
## 추론: the same order as the list. "Same use" = the same ItemEnchantScrollGroup
## bonuses and the same blessing. [퀘스트] scrolls and quest rewards are never
## taken by 일괄 사용 (TWILIGHT 설정); 개별 사용 still can.
const DEFINITIONS=preload("res://scripts/resources/current523_definition_rows.gd")
const ENHANCE=preload("res://scripts/crafting/patch523_enhancement.gd")
const DROPS=preload("res://scripts/loot/patch523_monster_drops.gd")
const NATIVE_FIELDS=preload("res://scripts/loot/current523_native_fields.gd")
const Forge=preload("res://scripts/ui/renewal_forge.gd")
const ELEMENTS: Array[String]=["지령","수령","화령","풍령"]
const NEVER: int=9223372036854775807

## The scroll's record: its physical unit's, else the catalog's.
static func record_of(world: Node, row: Dictionary) -> Dictionary:
	var physical: Variant=world.item_instances.get(str(row.get("instance_id","")),{})
	var record: Variant=physical.get("record",{}) if physical is Dictionary else {}
	return record if record is Dictionary and not (record as Dictionary).is_empty() else world._find_catalog_item_record(str(row.get("name","")))

## 0 이벤트, 1 각인, 2 비각인, from the original item name.
static func rank(name: String) -> int:
	if name.contains("(이벤트)") or name.contains("(사전예약)"):return 0
	return 1 if name.contains("(각인)") else 2

## Unix time the unit is deleted at (NEVER without one).
static func deletion(world: Node, row: Dictionary) -> int:
	var record: Dictionary=record_of(world,row)
	var at: int=NEVER
	if NATIVE_FIELDS.has_field(record,"source_delete_time_raw"):
		var date: int=DROPS.source_deadline_unix(int(NATIVE_FIELDS.field(record,"source_delete_time_raw")),int(world.ui_preferences.get("patch523_source_clock_offset_minutes",540)))
		if date>0:at=date
	var left: int=world.item_life523.remaining(str(row.get("instance_id","")))
	return mini(at,int(Time.get_unix_time_from_system())+left) if left>=0 else at

static func sorted(world: Node, rows: Array) -> Array:
	var keyed: Array=[]
	for row: Dictionary in rows:
		var name: String=str(row.name)
		var element: int=0
		for index: int in ELEMENTS.size():
			if name.contains(ELEMENTS[index]+"의 무기 강화 주문서"):element=index+1
		keyed.append([element,rank(name),deletion(world,row),str(row.reference),row])
	keyed.sort_custom(func(a: Array, b: Array) -> bool: return a.slice(0,4)<b.slice(0,4))
	return keyed.map(func(entry: Array) -> Dictionary: return entry[4])

## What the scroll does: its enchant group bonuses and its blessing ([] when it
## has no original group: such a scroll is only ever used by itself).
static func use_of(record: Dictionary, name: String, aliases: Dictionary) -> Array:
	var id: String=ENHANCE.item_id(record)
	if id.is_empty():id=str(aliases.get(name,""))
	var use: Array=[]
	for link: Dictionary in DEFINITIONS.related("ItemBonus","ItemClassID",int(id)):
		var bonus: Dictionary=DEFINITIONS.row("Bonus",int(link.get("BonusID",0)))
		if int(bonus.get("BonusTypeID",0)) in [2022,8352,8402]:use.append([int(bonus.BonusTypeID),int(bonus.get("Value",0)),int(bonus.get("BonusApplicationTargetID",0))])
	if use.is_empty():return []
	use.sort()
	return [int(record.get("source_bless_raw",1)),use]

static func locked(world: Node, row: Dictionary) -> bool:
	return world._item_locked(str(row.name)) or world._item_locked(str(row.name),str(row.get("instance_id","")))

## The held stacks 일괄 사용 takes for `scroll_name`, in order. A locked stack is
## passed over and not counted; owned_scrolls lists a locked name-only one.
static func pool(world: Node, scroll_name: String) -> Array:
	var aliases: Dictionary=world.ENHANCEMENT_SCROLL_ALIASES
	var stock: Dictionary=world._enhancement_stock(scroll_name,1)
	var own: Dictionary=stock.get("proof",{}).get("record",{})
	if own.is_empty():own=world._find_catalog_item_record(scroll_name)
	var use: Array=use_of(own,scroll_name,aliases)
	if use.is_empty():return []
	return sorted(world,Forge.owned_scrolls(world.hud).filter(func(row: Dictionary) -> bool:
		var name: String=str(row.name)
		if name.begins_with("[퀘스트]") or world.item_instances.get(str(row.get("instance_id","")),{}).has("quest_reward_receipt"):return false
		return int(row.count)>0 and not locked(world,row) and use_of(record_of(world,row),name,aliases)==use))

static func total(rows: Array) -> int:
	return rows.reduce(func(sum: int, row: Dictionary) -> int: return sum+int(row.count),0)

## The world's exact stack choice for the next roll.
static func select(world: Node, row: Dictionary) -> void:
	world._enhancement_scroll_selection={"name":str(row.name),"uid":str(row.instance_id)} if not str(row.get("instance_id","")).is_empty() else {}
