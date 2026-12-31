extends RefCounted
## 사용자 결정 2026-12-31: "낚시 관련된건 빼고". The original rows, the pack and
## every saved record stay as they are; the owners below stop offering them, so
## putting fishing back is taking their use of this file out.
##   LAND_IDS        기란 낚시터, 보물섬 낚시터 (not opened, entered, travelled to).
##   NPC_CLASS_IDS   마르코 (낚시 상점), 낚시터 텔레포터 폴, 기란 마을 텔레포터 (it only
##                   stands in 낚시터). A character saved there moves to Giran town.
##   MERCHANT_IDS    마르코's goods: 낚싯대 3, 마르코의 성장 비약.
##   RECIPE_IDS      종합 코인 선택 상자 paid with 낚시 메달 (other ways to the box
##                   stay), 낚시터 이용권 2, 암흑룡의 낚싯대. The 12 엠블럼 recipes
##                   stay: they are the one use of the 뱃지 the fishing 업적 give.
##   COLLECTION_IDS  the six that take 물에 젖은 equipment, which only 낚시 상자 give.
##                   What was registered and its effect are kept.
##   SLOT            낚싯대: a worn rod goes back to the bag, nothing can wear one.
## Kept: owned rods, fish, boxes and potions, and every quest (its progress,
## rewards and record).
const DECISION := "사용자 결정 2026-12-31 · 낚시 제외"
const NOTICE := "낚시는 사용하지 않습니다 · 물품은 가방에 보관됩니다"
const SLOT := "fishing_rod"
const LAND_IDS: Array[int] = [49661,49671]
const NPC_CLASS_IDS: Array[int] = [9341,9351,9371]
const MERCHANT_IDS: Array[int] = [2231]
const RECIPE_IDS: Array[String] = ["patch523:210551","patch523:212188","patch523:212198","patch523:214234"]
const COLLECTION_IDS: Array[int] = [35981,35991,36001,36011,36021,36031]
## The fishing 업적 the list shows. They still give their rewards in turn, and a
## line goes once its reward was received (사용자 결정 2026-12-31). The other
## fishing quests (pass, account) belong to no tab of the quest window.
const ACHIEVEMENT_IDS: Array[int] = [
	86091,86101,86111,86121,86131,86511,86521,86531,86541,86551,86561,86571,86581,86591,86601,89221,89231,89241,
	89251,89261,89271,89281,89291,89301,89311,89321,89331,89341,89351,89361]
## Original BonusType names of the fishing stats (낚시 숙련도, 낚시 성공률 …).
const BONUS_PREFIX := "Fishing"

static func land(id: Variant) -> bool:
	return typeof(id) in [TYPE_INT,TYPE_FLOAT] and int(id) in LAND_IDS

## The recipes without the fishing ones: the same read-only records in a new
## table; the accepted model keeps its own.
static func without_recipes(recipes: Dictionary) -> Dictionary:
	var kept: Dictionary = recipes.duplicate()
	for id: String in RECIPE_IDS: kept.erase(id)
	return kept
