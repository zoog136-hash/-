extends RefCounted
## Hunt experience rules that belong to the kill itself (scripts/world.gd
## _on_monster_died_timed). Kept apart from experience_progression.gd, which is
## an input of the device bakes.
##
## The hunting-ground multipliers are TWILIGHT's own (user balance request
## 2026-10-31, revived 2026-12-24); the 523 fields are named
## "m523_land_<Land.ID>", so the original Lands of the three places are listed.
## 신념의 탑 shares the dungeon card of 오만의 탑 but was never part of the
## request; the event trial Land, the 사신 tutorial Lands and the "[임시]" Lands
## without any Territory are not these hunting grounds.

const PROGRESSION = preload("res://scripts/experience_progression.gd")
const LAND_PREFIX: String = "m523_land_"
const LAND_MULTIPLIERS: Dictionary = {
	# 오만의 탑 입구, 1~10층, 정상
	46952:5.0, 22792:5.0, 22802:5.0, 22812:5.0, 22822:5.0, 22832:5.0, 22842:5.0,
	22852:5.0, 22862:5.0, 22872:5.0, 22882:5.0, 22901:5.0,
	# 지배의 탑 입구, 정상
	47233:20.0, 47223:20.0,
	# 에스카로스: 비탄의 동굴 (마을), 에스카로스
	47954:20.0, 47964:20.0,
}

## Multiplier of the monster's experience on this map: bosses included, blessing
## use not (it stays on the monster's own experience).
static func map_multiplier(map_id: String) -> float:
	if not map_id.begins_with(LAND_PREFIX): return PROGRESSION.map_exp_multiplier(map_id)
	return float(LAND_MULTIPLIERS.get(int(map_id.trim_prefix(LAND_PREFIX)), 1.0))

## Original AbsoluteExperienceAdditionPercent (BonusType 2542) is granted by
## these BuffClass rows only, and none of them also holds the ordinary
## ExperienceAdditionPercent (133): the whole "xp" of such a buff is absolute.
## Buffs in a save keep their BuffClass row, so running ones follow the rule too.
const ABSOLUTE_BUFFS: Dictionary = {
	52752:true,52952:true,53492:true,53583:true,53712:true,53722:true,54392:true,54502:true,55423:true,
	55611:true,55621:true,58191:true,58211:true,58913:true,58923:true,58933:true,59313:true,59972:true,
	60992:true,61114:true,61531:true,61601:true,61921:true,62011:true,62643:true,62653:true,62663:true,
	62673:true,63924:true,63934:true,64361:true,64392:true,64612:true,64622:true,65284:true,66674:true,
	66834:true,66844:true,67081:true,67331:true,67751:true,68123:true,68461:true,68781:true,69431:true,
	69441:true,70701:true,70711:true,72592:true,72602:true,73771:true,74382:true,74502:true,75623:true,
	75683:true,76278:true,77332:true,77548:true,78373:true,78858:true,78912:true,79952:true,81961:true,
	81981:true,83491:true,83501:true,83511:true,83664:true,83841:true,84051:true,84061:true,84071:true,
	84401:true,84411:true,85093:true,85153:true,85163:true,89163:true,89822:true,89832:true,91254:true,
	91544:true,91554:true,91564:true,91574:true,91584:true,93564:true,94014:true,94043:true,95152:true,
	95962:true,95972:true,95982:true,95992:true,96002:true,97342:true,99222:true,
}

static func is_absolute(buff: Variant) -> bool:
	if not buff is Dictionary or not buff.get("source_buff_class") is Dictionary: return false
	return ABSOLUTE_BUFFS.has(int(buff.source_buff_class.get("ID", 0)))

## DescData_Korean 444512/444552: the absolute bonus uses no blessing and is not
## affected by the blessing's experience rate. INFERRED: the original server
## formula is not published; the text is read as two separate shares of the
## monster's experience. `ordinary` is 1 + the (capped) ordinary bonuses.
static func gained(base: float, ordinary: float, blessing_rate: float, absolute_bonus: float) -> float:
	return base * ordinary * blessing_rate + base * absolute_bonus
