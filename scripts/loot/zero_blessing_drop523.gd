extends RefCounted
## What an NPC still drops while the Einasad benefit stage is 0 (empty gauge
## and no 드래곤의 보호): the original ItemClass.EinasadLevel of the rolled item.
## 0 = always, 1 = only from benefit stage 1. Evidence for the column: 2022-08
## 풍룡의 파편 (1) drops only with a blessing, 2024-03 타락한 영혼 결정 (0)
## drops at 0 (official notices). Before 2026-12-24 world._roll_drop kept every
## non-equipment item and only untradable equipment.
const SOURCE = preload("res://scripts/resources/current523_definition_rows.gd")

## The only exception, not an original rule: items the quests need, which
## EinasadLevel 1 would stop, keep dropping at stage 0 as before (quests are
## left as they were). ItemClass ID -> reason. To follow the original for them
## too, remove the QUEST_ITEMS line in drops() below; nothing else reads this.
##  - 퀘스트 목표: a QuestGoal of that item, with its Goal type and QuestIDs.
##  - 제작 재료: a slot of a recipe (ItemCraftID) on the way to an item a quest
##    wants produced or paid, whose candidates all stop at 0. A chain ends at a
##    material that is itself EinasadLevel 0.
##    Not listed: the skill books (169) of 각성서 조각. One of them makes the
##    fragment of 희귀 각성서 (ItemProduce 83652, 88091, 96634, 100232), and the
##    skill book merchant (MerchantGoods, 25 of them) sells them for adena.
##  - 상자: a box that holds an item or card named by a quest goal.
const QUEST_ITEMS: Dictionary = {
	744: "마물의 기운 · 퀘스트 목표 ItemPay 72354, 97404, 101002",
	767: "할파스의 집념 · 퀘스트 목표 ItemPay 72154",
	3642: "고급 가죽 · 퀘스트 목표 ItemPay 72314",
	3662: "고급 철 · 퀘스트 목표 ItemPay 72274, ItemProduce 83822, 88261, 96804, 100402",
	3682: "고급 천 · 퀘스트 목표 ItemPay 72194",
	3712: "고급 보석 · 퀘스트 목표 ItemPay 72234",
	19232: "오만의 탑 1층 이동 주문서 · 퀘스트 목표 ItemPay 72464, 72514",
	19352: "오만의 탑 2층 이동 주문서 · 퀘스트 목표 ItemPay 72564, 72614",
	19362: "오만의 탑 3층 이동 주문서 · 퀘스트 목표 ItemPay 72664, 72724",
	32991: "오만의 탑 4층 이동 주문서 · 퀘스트 목표 ItemPay 72774, 72824",
	33001: "오만의 탑 5층 이동 주문서 · 퀘스트 목표 ItemPay 72874, 72924",
	33011: "오만의 탑 6층 이동 주문서 · 퀘스트 목표 ItemPay 72974, 73014",
	65181: "오만의 탑 7층 이동 주문서 · 퀘스트 목표 ItemPay 73064, 73104",
	111573: "영혼석 파편 (각인) · 퀘스트 목표 ItemPay 84022, 88461, 97004, 100602",
	118692: "다크엘프 병사의 배지 · 퀘스트 목표 ItemPay 87801, 88711, 97244, 100842",
	203458: "고대 거인의 유물 (각인) · 퀘스트 목표 ItemPay 83982, 88421, 96964, 100562",
	223684: "풍룡의 파편 (각인) · 퀘스트 목표 ItemPay 83752, 88191, 96734, 100332, MerchantSellItem 83762, 88201, 96744, 100342",
	236672: "알비노의 혼령 · 퀘스트 목표 ItemPay 87781, 88691, 97224, 100822",
	236692: "알비노 분지 시간 충전석 (각인) · 퀘스트 목표 ItemBuy 87771, 88681, 97214, 100812",
	284024: "빛나는 각인 장비 상자 · 퀘스트 목표 ItemProduce 97524, 101122",
	3581: "축복 부여 주문서 · 제작 재료 196094 → 빛나는 각인 장비 상자",
	3732: "축복의 가루 · 제작 재료 12802 → 축복 부여 주문서 → 빛나는 각인 장비 상자",
	19342: "봉인된 축복 부여 주문서 · 제작 재료 12802 → 축복 부여 주문서 → 빛나는 각인 장비 상자",
	117544: "상급 축복의 가루 · 제작 재료 155852 → 각성의 가루 (ItemProduce 84142, 87981, 88581, 97124, 100722)",
	182471: "악마의 인장 · 제작 재료 116571 → 전설의 증표 → 상급 축복의 가루 → 각성의 가루",
	290232: "마력의 기운 · 제작 재료 215871 → 상급 축복의 가루 → 각성의 가루",
	355223: "태고의 조각 · 제작 재료 246313 → 알비노의 혼령",
	9161: "가속 물약 상자(각인) · 상자: 초록 물약 (각인) (ItemUse)",
	120672: "하급 오시리스의 보물상자 · 상자: 고급 가죽·철·천·보석",
	120682: "상급 오시리스의 보물상자 · 상자: 고급 가죽·철·천·보석",
	162222: "하급 쿠쿨칸의 보물상자 · 상자: 고급 가죽·철·천·보석",
	162232: "상급 쿠쿨칸의 보물상자 · 상자: 고급 가죽·철·천·보석",
	197441: "하급 아틀란티스의 보물상자 · 상자: 고급 가죽·철·천·보석",
	197451: "상급 아틀란티스의 보물상자 · 상자: 고급 가죽·철·천·보석",
	270514: "[변신 카드 상자] 지배자 기르타스 · 상자: 변신 카드 18722 (BuffCardGet 81281)",
	284608: "[마법인형 카드 상자] 지배자 기르타스 · 상자: 마법인형 카드 22393 (BuffCardGet 83343)",
	303158: "[성물 카드 상자] 지배자 기르타스의 뿔 · 상자: 성물 카드 23531 (BuffCardGet 85671)",
}

## ItemClass ID -> drops() of the original read lifetime `_generation`, so the
## row of an item is read once, not once per kill.
static var _known: Dictionary = {}
static var _generation: int = -1

## Whether the original column can be read for this item at all.
static func readable(item_class_id: int) -> bool:
	return item_class_id > 0 and not SOURCE.not_installed()

## Whether a rolled `item_class_id` (readable() above) drops at benefit stage 0.
static func drops(item_class_id: int) -> bool:
	if QUEST_ITEMS.has(item_class_id): return true
	if _generation != SOURCE.cache_generation():
		_generation = SOURCE.cache_generation()
		_known.clear()
	if not _known.has(item_class_id):
		_known[item_class_id] = int(SOURCE.row("ItemClass", item_class_id).get("EinasadLevel", 0)) <= 0
	return _known[item_class_id]
