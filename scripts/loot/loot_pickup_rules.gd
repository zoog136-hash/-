extends RefCounted
## 설정 > 조작 > 자동 획득 (Option_Tab_Hunt ListView_AutoGet): which floor items
## AUTO collects, and which the 줍기 button takes.
## Item kinds are the original tables' own: ItemClass.CategoryID (weapon, armor
## and accessory are 장비, potion is 물약) and ItemAcquisition, whose eight sub
## categories are the eight boxes of the 주문서 / 기타 rows. A kind the tables
## give no row for (and an item without an original ID) has no setting, so it
## is always collected. Grades compare by the original Grade.GradeValue; 다이아
## and a dungeon objective have no item grade, so no grade row leaves them.
## Every value is read again only when a setting changes (Prefs.revision).
const Prefs = preload("res://scripts/ui/original_ui/source_option_prefs.gd")
const ITEM_GRADE = preload("res://scripts/loot/current523_item_grade.gd")
const ACQUISITION = preload("res://scripts/acquisition523/item_acquisition523.gd")
const DEFINITIONS = preload("res://scripts/resources/current523_definition_rows.gd")
const NATIVE = preload("res://scripts/unconfirmed523/runtime.gd")
const NATIVE_FIELDS = preload("res://scripts/loot/current523_native_fields.gd")
## Weapon, Armor, Accessory, then the worn kinds without an ItemAcquisition row:
## Crown, Circlet, DominationStone, HolyGrail.
const EQUIPMENT_CATEGORIES: Array[int] = [1, 2, 43, 183, 10558, 10603, 10622]
const DUNGEON_OBJECTIVE := preload("res://scripts/dungeons/local_tower_host.gd").SOURCE_TAG
const POTION_CATEGORY: int = 3
const CURRENCY_CATEGORY: int = 122

## AUTO takes floor items before it attacks (아이템 우선 획득).
var loot_first: bool = true
## AUTO collects while the carried weight is at most this percent (0: no limit).
var weight_percent: int = 0
var _revision: int = -1
var _auto_all: bool = true
var _button_grade: int = 0
var _equipment_grade: int = 0
var _potions: bool = true
## ItemAcquisitionSubCategory ID -> collected.
var _boxes: Dictionary[int, bool] = {}
## ItemCategory ID -> ItemAcquisitionSubCategory ID (0: none).
var _sub_categories: Dictionary[int, int] = {}

func refresh() -> void:
	if _revision == Prefs.revision: return
	_revision = Prefs.revision
	_button_grade = Prefs.loot_grade(Prefs.LOOT_BUTTON_KEY)
	_equipment_grade = Prefs.loot_grade(Prefs.LOOT_EQUIPMENT_KEY)
	loot_first = Prefs.enabled(Prefs.LOOT_FIRST_KEY, true)
	_potions = Prefs.enabled(Prefs.LOOT_POTION_KEY, true)
	weight_percent = Prefs.loot_weight_percent()
	_boxes.clear()
	_sub_categories.clear()
	_auto_all = _equipment_grade == 0 and _potions
	for row: String in Prefs.LOOT_BOXES:
		var row_on: bool = Prefs.enabled(row, true)
		var boxes: Array = Prefs.LOOT_BOXES[row]
		for index: int in range(boxes.size()):
			var on: bool = row_on and Prefs.enabled("%s/Nd_Checkbox_Group/%d" % [row, index + 1], true)
			_boxes[int(boxes[index])] = on
			_auto_all = _auto_all and on

## Whether any row leaves items on the floor (else no item is looked at).
func filters(automatic: bool) -> bool:
	return not _auto_all or weight_percent > 0 if automatic else _button_grade > 0

## Weight units AUTO may still add under 아이템 자동 획득 무게 제한.
func weight_room(world: Node) -> int:
	@warning_ignore("integer_division")
	return world._carrying_capacity() * int(world.carried_weight.scale) * weight_percent / 100 - world._inventory_weight_units()

## Weightless items always fit: they do not move the bag toward the limit.
func fits(world: Node, item: Dictionary, quantity: int, room: int) -> bool:
	if int(NATIVE_FIELDS.field(item, "source_weight", item.get("weight", 1))) == 0: return true
	return world.carried_weight.unit(str(item.get("name", "")), world.item_weight_index) * quantity <= room

## `item` is the floor record's item (TwilightGroundLootManager.floor_item_record).
func allows(item: Dictionary, automatic: bool) -> bool:
	if not automatic: return _grade_value(item) >= _button_grade or item.get("slot") == "currency" or item.get("source") == DUNGEON_OBJECTIVE
	if _auto_all: return true
	var category: int = _category(item)
	if category in EQUIPMENT_CATEGORIES: return _equipment_grade == 0 or _grade_value(item) >= _equipment_grade
	if category == POTION_CATEGORY: return _potions
	return _boxes.get(_sub_category(category), true)

static func _grade_value(item: Dictionary) -> int:
	var grade: Dictionary = ITEM_GRADE.row(ITEM_GRADE.grade_id(item))
	# Without the original tables the numbered grades keep the same order.
	return int(grade.GradeValue) if grade.has("GradeValue") else TwilightDropVisual.GRADES.find(str(item.get("grade", ""))) + 1

static func _category(item: Dictionary) -> int:
	# 다이아 and the coins are wallet balances, not ItemClass drops.
	if str(item.get("slot", "")) == "currency": return CURRENCY_CATEGORY
	var category: Variant = NATIVE_FIELDS.field(item, "source_category_id")
	if category is int or category is float: return int(category)
	var id: int = NATIVE.native_id(item)
	# 오림의 증표 keeps its own bag name and declares the original currency item.
	if id <= 0 and item.get("source") == "twilight_dungeon_adaptation": id = int(item.get("declared_source_item", 0))
	return int(DEFINITIONS.row("ItemClass", id).get("CategoryID", 0)) if id > 0 else 0

func _sub_category(category: int) -> int:
	if not _sub_categories.has(category):
		_sub_categories[category] = int(ACQUISITION.classification(category).get("sub_category_id", 0))
	return _sub_categories[category]
