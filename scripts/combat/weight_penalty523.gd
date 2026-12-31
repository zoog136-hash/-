extends RefCounted
## Above LIMIT_PERCENT of the carrying capacity normal attacks and spell casts
## are refused (UIErrorTextData 1231, 1261, 1381 through ErrorMessage of the
## attack and spell protocols). Potions, shops, the warehouse and sales are no
## part of the rule.
##
## User decision 2026-12-31: "공격제한은 무게 83% 초과일 때만 해." Exactly 83%
## still attacks. The original ConstantData 342 WeightPenaltyLevel2 is 82 and
## is not read here; shown() puts 83 into the original sentences that name 82.
## The pickup limit (49/82%), the shop's 82.9% and the recovery limit (50%) are
## rules of their own and keep their numbers.
##
## Everything here reads the published character sheet (hud.character_state):
## its weight and capacity change with the bag, the worn items and the buffs
## only, so a check never adds the bag up again.
const TEXT = preload("res://scripts/ui/use_refusal_text.gd")
const LIMIT_PERCENT: int = 83
## The number in the original sentences below.
const ORIGINAL_PERCENT: int = 82
const ATTACK := [TEXT.ERROR_TABLE, 1231, "무게 게이지가 82%를 넘어 공격할 수 없습니다. 소지품을 정리해주세요."]
const RANGED_ATTACK := [TEXT.ERROR_TABLE, 1261, "무게 게이지가 82%를 넘어 공격할 수 없습니다. 소지품을 정리해주세요."]
const SPELL := [TEXT.ERROR_TABLE, 1381, "무게 게이지가 82%를 넘어 마법 스킬을 사용할 수 없습니다. 소지품을 정리해주세요."]
## {0}: the percent.
const UNABLE := [TEXT.TEXT_TABLE, 42752, "소지품 무게가 {0}%를 넘어 행동 불능 상태입니다."]
## Hud_TopMenu Label_UnableToAction.
const UNABLE_LABEL := [TEXT.TEXT_TABLE, 31443, "행동불가"]
## Sheet field: the character attacks and casts above the limit.
const FREE_KEY: String = "attack_over_weight"
## Name of BonusType 331; its sentence is "무게 82% 이상일 때 공격 가능".
const FREE_BONUS: String = "AttackAbleOverWeight"
const FREE_BONUS_ID: int = 331
## BonusType 331: the collection stat key
## (item_book523_runtime) of item collection 28172, and 헤라클레스 113902,
## whose learned passive (113962 -> BuffClass 89372) carries it, and the top 10
## of the 랭킹 (exp_rank_source523). Its other rows have no owner here: a test armour
## (2341) and three raid/tower forms (71602, 78784, 91331).
const FREE_COLLECTION_KEY: String = "attack_over_weight:flag"
const FREE_SPELLS: Array[int] = [113902]
## SpellBonus rows of BonusType 6984 IgnoreWeightOver. The player casts four:
## 디크리즈 웨이트 74, 고스트 셰이프 62714, 고스트 마리오네트 62734 and
## 고스트 렐릭 92903. The others are effects a skill sets off (고스트 카운터,
## 타이탄, 패러독스, 드래곤 아머(임팩트)) and never ask for a cast.
const IGNORING_SPELLS: Array[int] = [74, 62714, 62734, 62774, 63184, 63194, 92903, 93233, 114292, 114302, 114312, 123802]

## One of the original sentences above, as the player reads it.
static func sentence(entry: Array) -> String:
	return shown(TEXT.original(entry))

## An original sentence about this rule with its limit instead of the 82%.
static func shown(text: String) -> String:
	return text.replace("%d%%" % ORIGINAL_PERCENT, "%d%%" % LIMIT_PERCENT)

## Exactly the limit is still allowed. Weights are multiples of the
## bag unit, far coarser than the margin for the float.
static func above(weight: float, capacity: float) -> bool:
	return capacity > 0.0 and weight * 100.0 > capacity * LIMIT_PERCENT + 0.000001

## The sheet's character neither attacks nor casts.
static func unable(sheet: Dictionary) -> bool:
	return not sheet.get(FREE_KEY, false) and above(float(sheet.get("carried_points", 0.0)), float(sheet.get("carrying_capacity", 0)))

## Read once per full stat publish.
static func attacks_freely(world: Node) -> bool:
	if world.equipment_collections.bonus(FREE_COLLECTION_KEY) > 0.0 or _ranked(world): return true
	if world.original_skills == null: return false
	var catalog: Variant = world.original_skills.catalog
	for spell: int in FREE_SPELLS:
		var record: Dictionary = catalog.by_id.get(catalog.source523.record_for_spell(spell), {})
		if not record.is_empty() and catalog.owned(record): return true
	return false

## 랭킹 bonus '무게 82% 이상일 때 공격 가능' (shown as 83%) of the player.
static func _ranked(world: Node) -> bool:
	var users: Variant = world.get("ai_users")
	return users is Object and users.get("state") is Object and int(users.state.ranking.buff_value("player", "attack_over_weight")) > 0

static func ignores_weight(world: Node, skill: Dictionary) -> bool:
	if world.original_skills == null: return false
	var binding: Variant = world.original_skills.catalog.source523.bindings.get("skills", {}).get(str(skill.get("id", "")))
	return binding is Dictionary and int(binding.get("spell_id", 0)) in IGNORING_SPELLS

static func unable_text() -> String:
	return TEXT.original(UNABLE).replace("{0}", str(LIMIT_PERCENT))
