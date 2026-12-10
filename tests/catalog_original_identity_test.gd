extends SceneTree
## Every record in the actual Main item catalog carries an original identity
## (2026-12-10): an original ItemClass id, an m523: source id, or a wallet
## identity (currency_drops.wallet_identity). Records still without one are
## listed in data/catalog/non_original_records_pending.json, which may only
## shrink; any other identity-less record fails here. Wallet balances under the
## name key still load and resolve to their wallet record.
const QA = preload("res://tests/qa_class_selection.gd")
const CURRENCY = preload("res://scripts/loot/currency_drops.gd")
const PENDING_PATH := "res://data/catalog/non_original_records_pending.json"
var checks: int = 0
var failures: Array[String] = []

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("CATALOG_ORIGINAL_IDENTITY_FAIL ", label)

func _initialize() -> void:
	call_deferred("run")

static func identity_of(record: Dictionary) -> String:
	if int(record.get("source_item_class_id", 0)) > 0: return "item_class"
	if str(record.get("sourceId", "")).begins_with("m523:"): return "m523"
	var wallet: Dictionary = CURRENCY.wallet_identity(str(record.get("name", "")))
	if not wallet.is_empty():
		for key: String in wallet:
			if int(record.get(key, 0)) != int(wallet[key]): return ""
		return "wallet"
	return ""

func run() -> void:
	var pending: Dictionary = {}
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(PENDING_PATH))
	check(parsed is Dictionary and (parsed as Dictionary).get("entries") is Array, "the pending list is readable")
	if parsed is Dictionary:
		for entry: Variant in (parsed as Dictionary).get("entries", []):
			if entry is Dictionary: pending[str((entry as Dictionary).get("name", ""))] = true
	var world = load("res://Main.tscn").instantiate()
	root.add_child(world)
	world.set_process(false)
	world.save_timer = -100000.0
	check(QA.enter_game(world), "actual Main class confirmation")
	var unlisted: Array[String] = []
	var currency_without_identity: Array[String] = []
	var wallets_seen: Dictionary = {}
	var counts: Dictionary = {}
	for raw: Variant in world.catalog_db.get("아이템", []):
		if not raw is Dictionary: continue
		var record: Dictionary = raw
		var name_value: String = str(record.get("name", ""))
		var kind: String = identity_of(record)
		counts[kind if not kind.is_empty() else "none"] = int(counts.get(kind if not kind.is_empty() else "none", 0)) + 1
		if kind == "wallet": wallets_seen[name_value] = true
		if str(record.get("slot", "")) == "currency" and kind.is_empty(): currency_without_identity.append(name_value)
		if kind.is_empty() and not pending.has(name_value): unlisted.append(name_value)
	check(currency_without_identity.is_empty(), "every currency record names its original identity " + str(currency_without_identity))
	check(unlisted.is_empty(), "no identity-less catalog record outside the shrink-only list " + str(unlisted))
	for name_value: String in CURRENCY.CURRENCY_NAMES:
		check(wallets_seen.has(name_value), "%s is installed as an original wallet record" % name_value)
	# Saved wallet balances under the name key keep loading and resolving.
	world.inventory["명예 코인"] = 37
	world.inventory["다이아"] = 5
	check(world._save_game(true) == OK, "a save with wallet balances is written")
	world.inventory.erase("명예 코인")
	world.inventory.erase("다이아")
	world._load_game(true)
	check(int(world.inventory.get("명예 코인", 0)) == 37 and int(world.inventory.get("다이아", 0)) == 5, "wallet balances under the name key reload unchanged")
	var honor: Dictionary = world._find_catalog_item_record("명예 코인")
	check(str(honor.get("slot", "")) == "currency" and int(honor.get("source_wallet_item_class_id", 0)) == 3631, "명예 코인 resolves to its wallet record bound to original #3631")
	print("CATALOG_ORIGINAL_IDENTITY_RESULT ", JSON.stringify({"checks":checks, "failures":failures, "counts":counts, "pending":pending.size()}))
	world.queue_free()
	await process_frame
	quit(0 if failures.is_empty() else 1)
