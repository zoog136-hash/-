extends SceneTree
## Wallet records (user decision 2026-11-13: inventory key = wallet name) carry
## their original identity, and no TWILIGHT-own coin/diamond drop roll exists
## (removed 2026-12-10, user principle 2026-12-08 "원본대로").

const CURRENCY = preload("res://scripts/loot/currency_drops.gd")
const INVENTORY = preload("res://scripts/loot/patch523_item_inventory.gd")
const SHOP = preload("res://scripts/shop/source523_shop_runtime.gd")
var failures: Array[String] = []

func _initialize() -> void:
	call_deferred("_run")

func check(ok: bool, label: String) -> void:
	if not ok:
		failures.append(label)
		printerr("CURRENCY_DROP_FAIL: " + label)

func _run() -> void:
	var items: Array = [{"name":"아데나", "slot":"currency", "grade":"일반"}]
	CURRENCY.ensure_items(items)
	CURRENCY.ensure_items(items)
	check(items.size() == 6, "five wallets installed once")
	for raw: Variant in items:
		var row: Dictionary = raw as Dictionary
		if str(row.name) == "아데나": continue
		check(not CURRENCY.wallet_identity(str(row.name)).is_empty(), "%s carries an original identity" % row.name)
		check(str(row.get("sourceId", "")).is_empty() and str(row.get("desc", "")) == CURRENCY.WALLET_DESC, "%s keeps the wallet shape" % row.name)
	# The coin ids are exactly the original wallet rows the receipted supplier uses.
	for name_value: String in CURRENCY.COIN_NAMES:
		var id: int = int(CURRENCY.WALLET_ITEM_CLASS_IDS.get(name_value, 0))
		check(str(INVENTORY.COIN_WALLETS.get(id, "")) == name_value, "%s is original ItemClass %d" % [name_value, id])
	for id: int in SHOP.INTANGIBLE_BINDINGS:
		var wallet: String = str(SHOP.INTANGIBLE_BINDINGS[id])
		check(int(CURRENCY.WALLET_INTANGIBLE_IDS.get(wallet, 0)) == id, "%s is original intangible %d" % [wallet, id])
	check(int(CURRENCY.wallet_identity(CURRENCY.DIAMOND).get("source_currency_id", 0)) == 4, "다이아 is original Currency 4")
	check(CURRENCY.wallet_record("HP 물약").is_empty() and CURRENCY.wallet_record("임의 화폐").is_empty(), "no identity-less currency record is created")
	check(not CURRENCY.new().has_method("roll"), "no TWILIGHT-own coin/diamond roll")
	check(CURRENCY.canonical_name("인형코인") == "마법인형 제작 코인", "doll alias")
	check(CURRENCY.canonical_name("성물코인") == "성물 제작 코인", "relic alias")
	var catalog_items: Array = [{"name":"명예 코인","slot":"currency","sourceId":"source-owned"}]
	CURRENCY.ensure_items(catalog_items)
	check(catalog_items.size() == 5 and str((catalog_items[0] as Dictionary).get("sourceId","")) == "source-owned", "source item record never overridden")
	if failures.is_empty():
		print("CURRENCY_DROP_PASS")
	quit(0 if failures.is_empty() else 1)
