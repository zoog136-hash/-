extends SceneTree
## Every record in the actual Main item catalog carries an original identity
## (2026-12-10): an original ItemClass id, an m523: source id, a preserved
## numeric ItemClass identity proved against the original row, or a wallet
## identity (currency_drops.wallet_identity). Records still without one are
## listed in data/catalog/non_original_records_pending.json, which may only
## shrink; any other identity-less record fails here. Wallet balances under the
## name key still load and resolve to their wallet record.
const QA = preload("res://tests/qa_class_selection.gd")
const CURRENCY = preload("res://scripts/loot/currency_drops.gd")
const SOURCE = preload("res://scripts/resources/current523_definition_rows.gd")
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
	return _identity_of(record, func(id: int) -> Dictionary: return SOURCE.row("ItemClass", id))

## Main always uses the pinned shared source above. A supplied lookup lets the
## isolated checks exercise this same predicate without fabricating an archive.
static func _identity_of(record: Dictionary, original_item: Callable) -> String:
	if int(record.get("source_item_class_id", 0)) > 0: return "item_class"
	if str(record.get("sourceId", "")).begins_with("m523:"): return "m523"
	# Removed totems retain their exact catalog rows for startup bake identity
	# (docs/TOTEM523_REMOVAL.md). A numeric key alone is never sufficient.
	var source_value: Variant = record.get("sourceId")
	if record.get("source") == "lineagem_523_totem" and source_value is String:
		var source_id: String = source_value
		if source_id.is_valid_int() and int(source_id) > 0 and source_id == str(int(source_id)):
			var preserved: Variant = record.get("totem_source_item")
			if preserved is Dictionary and preserved.get("ID") == int(source_id):
				var original: Dictionary = original_item.call(int(source_id))
				if not original.is_empty() and original.get("ID") == int(source_id) and preserved == original:
					return "item_class"
	var wallet: Dictionary = CURRENCY.wallet_identity(str(record.get("name", "")))
	if not wallet.is_empty():
		for key: String in wallet:
			if int(record.get(key, 0)) != int(wallet[key]): return ""
		return "wallet"
	return ""

func identity_regressions() -> Dictionary:
	var original: Dictionary = {"ID":301694, "Name":"identity-contract-fixture", "DescID":1, "TestItem":false}
	var record: Dictionary = {"name":"토템 초기화 두루마리", "source":"lineagem_523_totem", "sourceId":"301694", "totem_source_item":original.duplicate(true)}
	var lookup: Callable = func(id: int) -> Dictionary: return original if id == 301694 else {}
	check(_identity_of(record, lookup) == "item_class", "fixture: canonical numeric identity with the matching original row")
	for source_id: Variant in ["0301694", "+301694", "301694.0", "0", "-301694", 301694]:
		var changed: Dictionary = record.duplicate(true)
		changed.sourceId = source_id
		check(_identity_of(changed, lookup).is_empty(), "fixture: non-canonical numeric identity refused " + str(source_id))
	var changed: Dictionary = record.duplicate(true)
	changed.source = "unverified-provider"
	check(_identity_of(changed, lookup).is_empty(), "fixture: another provider cannot claim the preserved-row identity")
	changed = record.duplicate(true)
	changed.erase("totem_source_item")
	check(_identity_of(changed, lookup).is_empty(), "fixture: numeric sourceId alone is not evidence")
	changed = record.duplicate(true)
	changed.totem_source_item.ID = 301695
	check(_identity_of(changed, lookup).is_empty(), "fixture: preserved row ID must match sourceId")
	changed = record.duplicate(true)
	changed.totem_source_item.Name = "changed-row"
	check(_identity_of(changed, lookup).is_empty(), "fixture: preserving only the ID is insufficient")
	changed = record.duplicate(true)
	changed.totem_source_item.erase("ID")
	check(_identity_of(changed, lookup).is_empty(), "fixture: preserved row without its ID is refused")
	changed = record.duplicate(true)
	changed.sourceId = "301695"
	changed.totem_source_item.ID = 301695
	check(_identity_of(changed, lookup).is_empty(), "fixture: invented ID absent from the source is refused")
	check(_identity_of(record, func(_id: int) -> Dictionary: return {}).is_empty(), "fixture: absent source row is refused")
	check(_identity_of(record, func(_id: int) -> Dictionary: return {"ID":301695}).is_empty(), "fixture: another source row is refused")
	check(identity_of({"source_item_class_id":549}) == "item_class" and identity_of({"sourceId":"m523:item:549"}) == "m523", "existing ItemClass and m523 identities keep their meaning")
	if SOURCE.not_installed():
		check(identity_of(record).is_empty(), "the real shared source rejects fixture evidence when no original is installed")
		return {"fixture":"identity predicate only; no original archive or Main scene", "original_source":"not_installed"}
	var source_row: Dictionary = SOURCE.row("ItemClass", 301694)
	check(not source_row.is_empty(), "installed shared source has original ItemClass #301694")
	if not source_row.is_empty():
		var actual: Dictionary = record.duplicate(true)
		actual.totem_source_item = source_row
		check(identity_of(actual) == "item_class", "the real pinned ItemClass row proves the numeric identity")
	return {"fixture":"identity predicate only; no Main scene", "original_source":"shared_source_checked"}

func run() -> void:
	var identity_evidence: Dictionary = identity_regressions()
	if OS.get_cmdline_user_args().has("--identity-only"):
		print("CATALOG_ORIGINAL_IDENTITY_RESULT ", JSON.stringify({"checks":checks, "failures":failures, "mode":"identity_only", "evidence":identity_evidence, "skipped":true, "skip_reason":"actual Main catalog and wallet save/load checks were not run"}))
		quit(0 if failures.is_empty() else 1)
		return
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
	print("CATALOG_ORIGINAL_IDENTITY_RESULT ", JSON.stringify({"checks":checks, "failures":failures, "counts":counts, "pending":pending.size(), "identity_evidence":identity_evidence}))
	world.queue_free()
	await process_frame
	quit(0 if failures.is_empty() else 1)
