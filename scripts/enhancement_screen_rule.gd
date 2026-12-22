extends RefCounted
## Presentation rules of 강화 read from the original 523 tables. Kept apart from
## patch523_enhancement.gd, whose bytes key several sealed startup models.
const DEFINITIONS=preload("res://scripts/resources/current523_definition_rows.gd")
const ENHANCE=preload("res://scripts/crafting/patch523_enhancement.gd")

## Whether a roll shows the full 강화 결과 screen: from the level its group's
## ItemEnchantProbabilityGroup.ShowEnchnatEffectLevel (sic) names on, 0 =
## always. 추론: the level compared is the one before the roll (6 / 4 are the
## first unsafe levels of the default weapon / armour groups, and 장인의 무기
## 마법 주문서 names 9 and only takes +9 items). A roll without an original
## group keeps TWILIGHT's rule: every roll but a guaranteed safe success.
static func shows_screen(result: String, from_level: int, to_level: int, chance: Dictionary) -> bool:
	var row: Dictionary=DEFINITIONS.row("ItemEnchantProbabilityGroup",int(chance.get("group",0))) if int(chance.get("group",0))>0 else {}
	if row.has("ShowEnchnatEffectLevel"):return from_level>=int(row.ShowEnchnatEffectLevel)
	return not ENHANCE.safe_success(result,from_level,to_level,chance)

## ItemEnchantScrollGroup.IsMultiEnchantUse of every group the scroll names
## (Bonus 2022 / 8352). True without an original group.
static func multi_usable(scroll_class_id: int) -> bool:
	if scroll_class_id<=0:return true
	for link: Dictionary in DEFINITIONS.related("ItemBonus","ItemClassID",scroll_class_id):
		var bonus: Dictionary=DEFINITIONS.row("Bonus",int(link.get("BonusID",0)))
		if int(bonus.get("BonusTypeID",0)) in [2022,8352] and DEFINITIONS.row("ItemEnchantScrollGroup",int(bonus.get("Value",0))).get("IsMultiEnchantUse",true)==false:return false
	return true
