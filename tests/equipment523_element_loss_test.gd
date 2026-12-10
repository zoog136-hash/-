extends SceneTree
## Element loss retires an original elemental smith (2026-12-10).
## The TWILIGHT 속성 변경/초기화 주문서 records and their consumable_service
## change/reset paths are removed: the original assigns elements only through
## the elemental smith tables, and the original conversion/remover scrolls
## (ScrollElementalConversion 2751/4511/126472/175572, ScrollElementalRemover
## 126482/198031) go through scripts/equipment523/element_management.gd. This
## checks that path's element-loss rule; the original commit (receipted debit,
## sealed save) needs the original definitions.

const Consumer = preload("res://scripts/consumable_service.gd")
const RULES = preload("res://scripts/consumable_rules.gd")
const ELEMENT = preload("res://scripts/equipment523/element_management.gd")
var failures: Array[String] = []
var checks: int = 0

func _initialize() -> void:
	var old: Dictionary = {"source_id":1,"bonus_ids":[1],"preserve":"old evidence"}
	var weapon: Dictionary = {"name":"검","element":"fire","element_level":3,"equipment523":{"elemental_smith":old.duplicate(true),"unrelated":17}}
	var before: Dictionary = weapon.duplicate(true)
	var removed: Dictionary = ELEMENT.element_loss(weapon, false, "")
	check(weapon == before,"element loss never edits the live weapon in place")
	check(not removed.equipment523.has("elemental_smith"),"removal retires smith permanently")
	check(removed.element == "" and removed.element_level == 0,"removal clears element and level together")
	check(removed.equipment523_retired_elemental_smith == old,"source evidence retained outside active namespace")
	check(removed.equipment523.unrelated == 17 and removed.name == "검","unrelated option and identity survive")
	removed.element = "fire"
	removed.element_level = 3
	check(not removed.equipment523.has("elemental_smith"),"same-element reenchantment cannot revive retired smith")
	var converted: Dictionary = ELEMENT.element_loss(weapon, true, "water")
	check(converted.element == "water" and converted.element_level == 3,"conversion changes only the element")
	check(not converted.equipment523.has("elemental_smith") and converted.equipment523_retired_elemental_smith == old,"conversion also retires the smith")
	var plain: Dictionary = {"name":"검","element":"fire","element_level":2,"equipment523":{"unrelated":17}}
	var plain_removed: Dictionary = ELEMENT.element_loss(plain, false, "")
	check(not plain_removed.has("equipment523_retired_elemental_smith") and plain_removed.equipment523 == {"unrelated":17},"no smith: nothing is invented as retired evidence")
	# The original scrolls stay the only change/remove path: 속성 변환 주문서
	# (ScrollElementalConversion) and 속성 제거 주문서 (ScrollElementalRemover).
	check(ELEMENT.CONVERT_IDS == [2751, 4511, 126472, 175572] and ELEMENT.REMOVE_IDS == [126482, 198031],"original conversion/remover scroll IDs unchanged")
	var source: String = FileAccess.get_file_as_string("res://scripts/equipment523/element_management.gd")
	check(source.contains("payload.item_instances[target_uid] = element_loss(payload.item_instances[target_uid], convert, choice)"),"the original commit applies exactly this element-loss rule")
	check(ELEMENT.kind({}) == "" and ELEMENT.kind({"source_item_class_id":2751}) == "","a record without its original definition is never a change/remove scroll")
	for name: String in ["속성 변경 주문서","속성 초기화 주문서"]:
		check(RULES.definition(name).is_empty(),"non-original %s has no consumable rule" % name)
	var methods: Array = (Consumer as Script).get_script_method_list().map(func(m: Dictionary) -> String: return str(m.name))
	check(not methods.has("apply_element_management") and not methods.has("_apply_processed_element_management"),"no name-keyed change/reset path beside the original scrolls")
	print("EQUIPMENT523_ELEMENT_LOSS_RESULT ",JSON.stringify({"checks":checks,"failures":failures}))
	quit(0 if failures.is_empty() else 1)

func check(ok: bool,label: String) -> void:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("EQUIPMENT523_ELEMENT_LOSS_FAIL: ",label)
