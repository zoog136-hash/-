extends RefCounted
## Wallet currencies (user decision 2026-11-13: inventory key = wallet name).
## Each wallet record names its original identity: the four coins are the
## original ItemClass rows (patch523_item_inventory.COIN_WALLETS), 다이아 and
## 마일리지 the original MerchantGoods intangible bindings
## (source523_shop_runtime.INTANGIBLE_BINDINGS 2/1) and 다이아 also Currency 4.
## Hunting diamonds are an explicit additional reward on paid kills (2026-12-12).
## The removed name-list roll stays removed. Coins still require original rows.
const CURRENCY_NAMES = ["명예 코인", "변신 제작 코인", "마법인형 제작 코인", "성물 제작 코인", "다이아"]
const COIN_NAMES = ["명예 코인", "변신 제작 코인", "마법인형 제작 코인", "성물 제작 코인"]
const DIAMOND: String = "다이아"
const MILEAGE: String = "마일리지"
const WALLET_ITEM_CLASS_IDS: Dictionary = {"명예 코인":3631, "변신 제작 코인":3242, "마법인형 제작 코인":3252, "성물 제작 코인":246058}
const WALLET_INTANGIBLE_IDS: Dictionary = {"다이아":2, "마일리지":1}
const WALLET_CURRENCY_IDS: Dictionary = {"다이아":4}
const WALLET_DESC: String = "보유 재화 · 기존 인벤토리와 저장 데이터에 누적"
const NAME_ALIASES = {
	"명예코인":"명예 코인", "변신 코인":"변신 제작 코인",
	"변신코인":"변신 제작 코인", "인형 코인":"마법인형 제작 코인",
	"인형코인":"마법인형 제작 코인", "마법인형 코인":"마법인형 제작 코인",
	"성물 코인":"성물 제작 코인", "성물코인":"성물 제작 코인"
}

static func hunt_diamond(record: Dictionary) -> bool:
	var item: Variant = record.get("item_record")
	var amount: Variant = record.get("quantity")
	return record.get("item_name") == DIAMOND and item is Dictionary and item.get("name") == DIAMOND \
		and item.get("source") == "original_wallet" and item.get("source_currency_id") == WALLET_CURRENCY_IDS[DIAMOND] \
		and item.get("source_intangible_id") == WALLET_INTANGIBLE_IDS[DIAMOND] and item.get("hunt_reward") == true \
		and not record.has("physical_item") and not record.get("player_dropped",false) and not str(record.get("hunt_batch","")).is_empty() \
		and (amount is int or amount is float) and amount >= 1 and amount <= 10 and amount == int(amount)

static func canonical_name(raw: String) -> String:
	var clean: String = raw.strip_edges()
	return str(NAME_ALIASES.get(clean, clean))

## The original identity a wallet record carries; empty for a non-wallet name.
static func wallet_identity(name_value: String) -> Dictionary:
	if WALLET_ITEM_CLASS_IDS.has(name_value):
		return {"source_wallet_item_class_id":int(WALLET_ITEM_CLASS_IDS[name_value])}
	if WALLET_INTANGIBLE_IDS.has(name_value):
		var identity: Dictionary = {"source_intangible_id":int(WALLET_INTANGIBLE_IDS[name_value])}
		if WALLET_CURRENCY_IDS.has(name_value): identity["source_currency_id"] = int(WALLET_CURRENCY_IDS[name_value])
		return identity
	return {}

## One wallet record shape for every installer. Empty for a non-wallet name:
## no identity-less currency record is ever created.
static func wallet_record(name_value: String, desc: String = WALLET_DESC) -> Dictionary:
	var identity: Dictionary = wallet_identity(name_value)
	if identity.is_empty(): return {}
	var record: Dictionary = {
		"name":name_value, "grade":"일반", "type":"화폐", "slot":"currency",
		"weight":0, "stackable":true, "droppable":false, "sellable":false,
		"desc":desc, "source":"original_wallet"
	}
	record.merge(identity, true)
	return record

static func ensure_items(items: Array) -> void:
	# Add absent wallets only; never overwrite a newer source-linked record,
	# source ID, icon or grade. Use the existing stackable inventory/save path.
	var existing: Dictionary = {}
	for raw: Variant in items:
		if raw is Dictionary:
			existing[str((raw as Dictionary).get("name", ""))] = true
	for currency_name: String in CURRENCY_NAMES:
		if existing.has(currency_name):
			continue
		items.append(wallet_record(currency_name))
