extends RefCounted
## The original class filter (Common_ButtonSet_Class: Btn_<class>_On / _Off
## and the 거래소 / 제작 list sort button) over the original
## ItemClassLimit table: an item with ItemClassLimit rows is usable only by
## those ClassIDs; an item without rows is usable by every class.
const SOURCE=preload("res://scripts/resources/current523_definition_rows.gd")
const CLASSES=preload("res://scripts/characters/class_catalog.gd")
## Common_ButtonSet_Class button stem -> original ClassID (class_catalog JOB_NAMES).
const BUTTON_CLASS: Dictionary={"knight":1,"elf":2,"magician":3,"prince":8,"darkelf":4,"gunner":34,
	"berserker":5,"darkknight":52,"saintpaladin":81,"warrior":7,"reaper":94,"godthunder":111,"spellblade":142}
static var _memo: Dictionary={}
static var _memo_generation: int=-1

## The ClassIDs allowed to use `item_class_id` ([] = every class).
static func classes_of(item_class_id: int) -> Array:
	var generation: int=SOURCE.cache_generation()
	if generation!=_memo_generation:
		_memo.clear()
		_memo_generation=generation
	if _memo.has(item_class_id):return _memo[item_class_id]
	var found: Array=[]
	if item_class_id>0:
		for row: Dictionary in SOURCE.related("ItemClassLimit","ItemClassID",item_class_id):
			var id: int=int(row.get("ClassID",0))
			if id>0 and not found.has(id):found.append(id)
	_memo[item_class_id]=found
	return found

## True when class `class_id` (0: 전체) may use the item.
static func allows(item_class_id: int, class_id: int) -> bool:
	if class_id<=0:return true
	var allowed: Array=classes_of(item_class_id)
	return allowed.is_empty() or allowed.has(class_id)

## The class name of the original button caption (전체 for 0).
static func label(class_id: int) -> String:
	if class_id<=0:return "전체"
	return str(CLASSES.JOB_NAMES.get(class_id,"전체"))
