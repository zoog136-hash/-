extends RefCounted
## 전리품 상점: the original rows of the castle shop (MarketDisplay category 43)
## that TWILIGHT sells to the holder of the castle, once a day each from midnight
## KST and not while its siege runs (SIEGEMANAGE_TAB_SHOP texts). 국왕의 코인 상자
## (70021) and the other castle rows deliver removed siege items or belong to
## other servers, and 아덴 성's two time chargers have a weekly limit whose day is
## not known: they stay refused.
const CASTLES: Dictionary = {3:[69991,70001,70011],54:[87318,87328],68:[87348,87358]}
const OFFERS: Array[int] = [69991,70001,70011,87318,87328,87348,87358]
## Restriction kinds only these rows have: the clan's daily total (one member
## here), an unnamed one with value 1, and the owned castle.
const MET: Array[int] = [7,8,15]
const RESET_HOUR: int = 0

static func castle_of(offer: int) -> int:
	for castle: int in CASTLES: if CASTLES[castle].has(offer): return castle
	return 0

static func war_of(world: Variant) -> Object:
	var users: Variant = world.get("ai_users") if world is Object else null
	var war: Variant = users.get("war") if users is Object else null
	return war if war is Object else null

## The merchants' siege hours: while the player stands in the siege. Elsewhere
## they sell on, so that a hunt's own shopping is not stopped by it (TWILIGHT:
## the original closes these rows for everyone in siege time).
static func siege_running(world: Variant) -> bool:
	return war_of(world) != null and world.ai_users.siege_war().active()

## Why `offer` is not for sale now ("" = it is, or it is no castle row).
static func refusal(world: Variant, offer: int) -> String:
	if not OFFERS.has(offer): return ""
	var war: Object = war_of(world)
	if war != null: war = world.ai_users.castle_war(castle_of(offer))
	if war == null or not war.owned(): return "%s을 가진 혈맹만 구매할 수 있습니다" % {3:"켄트 성",54:"기란 성",68:"아덴 성"}[castle_of(offer)]
	return "공성 중에는 구매할 수 없습니다" if war.running() else ""

static func met(offer: int, row: Dictionary) -> bool:
	if not OFFERS.has(offer) or not int(row.MarketRestrictionTypeId) in MET: return false
	return int(row.MarketRestrictionTypeId) != 15 or (int(row.ValueUnitId) == 10634 and int(row.Value) == castle_of(offer))
