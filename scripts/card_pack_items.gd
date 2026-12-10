extends RefCounted
class_name TwilightCardPackItems

## Retired 2026-12-10 (original-only policy): six TWILIGHT-only draw tickets
## with no original ItemClass identity. They have no catalog record and no use
## any more; the original 523 draw tickets are sold and used through
## scripts/shop/source523_inventory_tickets.gd. Only the names remain, so a
## save that still holds one keeps it untouched (the legacy item migration
## never deletes these keys).
const RETIRED_NAMES: Array[String] = [
	"최상급 변신 뽑기권", "최상급 변신 뽑기권 11회 팩",
	"최상급 마법인형 뽑기권", "최상급 마법인형 뽑기권 11회 팩",
	"최상급 성물 뽑기권", "최상급 성물 뽑기권 11회 팩"
]

static func is_retired(item_name: String) -> bool:
	return item_name in RETIRED_NAMES
